import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/services/app_version_service.dart';
import '../../../../core/widgets/animated_gradient_background.dart';
import '../../../../core/widgets/glass_container.dart';
import '../../../../core/widgets/pulse_loading.dart';

class AppUpdateRequiredPage extends StatefulWidget {
  final VersionCheckResult checkResult;
  final VoidCallback onRetry;

  const AppUpdateRequiredPage({
    super.key,
    required this.checkResult,
    required this.onRetry,
  });

  @override
  State<AppUpdateRequiredPage> createState() => _AppUpdateRequiredPageState();
}

class _AppUpdateRequiredPageState extends State<AppUpdateRequiredPage> {
  late VersionCheckResult _currentResult;
  bool _isChecking = false;
  bool _isDownloading = false;
  bool _cancelled = false;
  double? _progress;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _statusText;
  String? _feedbackText;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    _currentResult = widget.checkResult;
    if (_currentResult.githubRelease == null) {
      _refreshSilently();
    }
  }

  Future<void> _refreshSilently() async {
    final result = await AppVersionService.checkVersion(includeGitHub: true);
    if (mounted) {
      setState(() => _currentResult = result);
      if (result.isSupported) {
        widget.onRetry();
      }
    }
  }

  Future<void> _handleRefresh() async {
    setState(() {
      _isChecking = true;
      _feedbackText = null;
    });
    final result = await AppVersionService.checkVersion(includeGitHub: true);
    if (mounted) {
      setState(() {
        _isChecking = false;
        _currentResult = result;
      });
      if (result.isSupported) {
        widget.onRetry();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Still requires update to v${result.minRequiredVersion} (Installed: v${result.installedVersion})',
            ),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }

  Future<void> _handleDownloadAndInstall() async {
    setState(() {
      _isDownloading = true;
      _cancelled = false;
      _progress = null;
      _receivedBytes = 0;
      _totalBytes = 0;
      _statusText = 'Connecting to GitHub Releases...';
      _feedbackText = null;
      _feedbackIsError = false;
    });

    final outcome = await AppVersionService.downloadAndInstallUpdate(
      _currentResult,
      isCancelled: () => _cancelled,
      onStatus: (status) {
        if (mounted) setState(() => _statusText = status);
      },
      onProgress: (received, total) {
        if (mounted) {
          setState(() {
            _receivedBytes = received;
            _totalBytes = total;
            _progress = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
          });
        }
      },
    );

    if (mounted) {
      setState(() {
        _isDownloading = false;
        _statusText = null;
        _feedbackText = outcome.message;
        _feedbackIsError = !outcome.success;
      });
    }
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 KB';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final asset = _currentResult.recommendedAsset;
    final primaryLabel = kIsWeb
        ? 'Open Release & Refresh Web App'
        : (_currentResult.canDirectDownload
            ? (asset != null && asset.formattedSize.isNotEmpty
                ? 'Download & Install v${_currentResult.latestVersion} (${asset.formattedSize})'
                : 'Download & Install v${_currentResult.latestVersion}')
            : 'Open GitHub Releases');

    return Scaffold(
      body: AnimatedGradientBackground(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Warning Shield Icon
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.red.withValues(alpha: 0.15),
                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5), width: 2),
                    ),
                    child: const Icon(
                      Icons.system_security_update_warning_rounded,
                      color: Colors.redAccent,
                      size: 64,
                    ),
                  ),
                  const SizedBox(height: 24),

                  Text(
                    'App Update Required',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),

                  Text(
                    'This version of AssetPulse Pro is out of date and cannot connect to plant services.',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),

                  GlassContainer(
                    width: double.infinity,
                    borderRadius: 18,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          _buildVersionRow('Installed Version:', 'v${_currentResult.installedVersion}', Colors.redAccent),
                          const SizedBox(height: 10),
                          _buildVersionRow('Minimum Required:', 'v${_currentResult.minRequiredVersion}', Colors.orangeAccent),
                          const SizedBox(height: 10),
                          _buildVersionRow('Latest GitHub Release:', 'v${_currentResult.latestVersion}', Colors.greenAccent),
                          const Divider(height: 24, color: Colors.white12),
                          Text(
                            _currentResult.message.isNotEmpty
                                ? _currentResult.message
                                : (kIsWeb
                                    ? 'Please reload or clear your browser cache (Ctrl+Shift+R or Ctrl+F5) to load v${_currentResult.latestVersion}.'
                                    : 'Download and install v${_currentResult.latestVersion} directly from GitHub Releases.'),
                            style: const TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
                            textAlign: TextAlign.center,
                          ),
                          if (_currentResult.releaseNotes.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              constraints: const BoxConstraints(maxHeight: 130),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.white10),
                              ),
                              child: SingleChildScrollView(
                                child: Text(
                                  _currentResult.releaseNotes,
                                  style: const TextStyle(fontSize: 11, color: Colors.white70, height: 1.35),
                                ),
                              ),
                            ),
                          ],
                          if (_isDownloading) ...[
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                const PulseLoading(size: 16, color: Colors.white),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _statusText ?? 'Downloading...',
                                    style: const TextStyle(fontSize: 11.5, color: Colors.white, fontWeight: FontWeight.w600),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (_progress != null)
                                  Text(
                                    '${(_progress! * 100).toStringAsFixed(0)}%',
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.greenAccent),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: _progress,
                                minHeight: 6,
                                backgroundColor: Colors.white12,
                                valueColor: const AlwaysStoppedAnimation<Color>(Colors.greenAccent),
                              ),
                            ),
                            if (_receivedBytes > 0) ...[
                              const SizedBox(height: 4),
                              Text(
                                _totalBytes > 0
                                    ? '${_formatBytes(_receivedBytes)} / ${_formatBytes(_totalBytes)}'
                                    : _formatBytes(_receivedBytes),
                                style: const TextStyle(fontSize: 10.5, color: Colors.white54),
                              ),
                            ],
                          ],
                          if (_feedbackText != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: (_feedbackIsError ? Colors.redAccent : Colors.greenAccent).withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: (_feedbackIsError ? Colors.redAccent : Colors.greenAccent).withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                _feedbackText!,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: _feedbackIsError ? Colors.redAccent : Colors.greenAccent,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Primary Download & Install button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isDownloading ? Colors.redAccent : AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: Icon(_isDownloading ? Icons.close : Icons.download_rounded, size: 20),
                      label: Text(
                        _isDownloading ? 'Cancel Download' : primaryLabel,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                      ),
                      onPressed: _isDownloading
                          ? () => setState(() => _cancelled = true)
                          : _handleDownloadAndInstall,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Secondary Check Again & Browser buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          icon: _isChecking
                              ? const PulseLoading(size: 16, color: Colors.white)
                              : const Icon(Icons.refresh, color: Colors.white70, size: 18),
                          label: Text(
                            _isChecking ? 'Checking...' : 'Check Again',
                            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                          ),
                          onPressed: _isChecking || _isDownloading ? null : _handleRefresh,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          icon: const Icon(Icons.open_in_new, color: Colors.white70, size: 16),
                          label: const Text(
                            'GitHub Page',
                            style: TextStyle(color: Colors.white70, fontSize: 12.5),
                          ),
                          onPressed: () => AppVersionService.openReleaseUrl(_currentResult.releaseUrl),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  TextButton.icon(
                    icon: Icon(kIsWeb ? Icons.refresh : Icons.power_settings_new, color: Colors.white54, size: 16),
                    label: Text(
                      kIsWeb ? 'Reload Web App' : 'Quit App',
                      style: const TextStyle(color: Colors.white54, fontSize: 12.5),
                    ),
                    onPressed: () {
                      if (kIsWeb) {
                        _handleRefresh();
                      } else {
                        SystemNavigator.pop();
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVersionRow(String label, String value, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Text(
            value,
            style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12.5),
          ),
        ),
      ],
    );
  }
}
