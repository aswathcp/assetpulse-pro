import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../constants/app_colors.dart';
import '../services/app_version_service.dart';
import 'pulse_loading.dart';

/// Prompts the user when a newer GitHub Release is available and handles
/// in-app download + OS installer launch (with browser fallback).
class UpdateAvailableDialog extends StatefulWidget {
  final VersionCheckResult checkResult;
  final bool isForced;

  const UpdateAvailableDialog({
    super.key,
    required this.checkResult,
    this.isForced = false,
  });

  static Future<void> show(
    BuildContext context,
    VersionCheckResult checkResult, {
    bool isForced = false,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: !isForced,
      builder: (_) => UpdateAvailableDialog(
        checkResult: checkResult,
        isForced: isForced,
      ),
    );
  }

  @override
  State<UpdateAvailableDialog> createState() => _UpdateAvailableDialogState();
}

class _UpdateAvailableDialogState extends State<UpdateAvailableDialog> {
  bool _isDownloading = false;
  bool _cancelled = false;
  double? _progress;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _statusText;
  String? _errorText;
  String? _successText;

  String get _primaryActionLabel {
    if (kIsWeb) return 'Open Release & Refresh';
    if (widget.checkResult.canDirectDownload) {
      final size = widget.checkResult.recommendedAsset?.formattedSize ?? '';
      return size.isNotEmpty ? 'Download & Install ($size)' : 'Download & Install';
    }
    return 'Open GitHub Release';
  }

  Future<void> _startUpdate() async {
    setState(() {
      _isDownloading = true;
      _cancelled = false;
      _progress = null;
      _receivedBytes = 0;
      _totalBytes = 0;
      _statusText = 'Preparing update...';
      _errorText = null;
      _successText = null;
    });

    final outcome = await AppVersionService.downloadAndInstallUpdate(
      widget.checkResult,
      isCancelled: () => _cancelled,
      onStatus: (status) {
        if (!mounted) return;
        setState(() => _statusText = status);
      },
      onProgress: (received, total) {
        if (!mounted) return;
        setState(() {
          _receivedBytes = received;
          _totalBytes = total;
          _progress = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
        });
      },
    );

    if (!mounted) return;
    setState(() {
      _isDownloading = false;
      if (outcome.success) {
        _successText = outcome.message;
        _statusText = null;
      } else {
        _errorText = outcome.message;
        _statusText = null;
      }
    });
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 KB';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final release = widget.checkResult.githubRelease;
    final publishedText = release?.publishedAt != null
        ? DateFormat('dd MMM yyyy').format(release!.publishedAt!.toLocal())
        : null;
    final asset = widget.checkResult.recommendedAsset;

    return PopScope(
      canPop: !widget.isForced && !_isDownloading,
      child: AlertDialog(
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: (widget.isForced ? Colors.redAccent : AppColors.primary).withValues(alpha: 0.35),
          ),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (widget.isForced ? Colors.redAccent : AppColors.primary).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                widget.isForced ? Icons.system_security_update_warning_rounded : Icons.system_update_rounded,
                color: widget.isForced ? Colors.redAccent : AppColors.primary,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.isForced ? 'Required Update Available' : 'New Update Available',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    publishedText != null
                        ? 'v${widget.checkResult.latestVersion} • $publishedText'
                        : 'AssetPulse Pro v${widget.checkResult.latestVersion}',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Version comparison pills
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _VersionPill(
                        label: 'Installed',
                        version: 'v${widget.checkResult.installedVersion}',
                        color: Colors.orangeAccent,
                      ),
                      const Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.grey),
                      _VersionPill(
                        label: 'Latest',
                        version: 'v${widget.checkResult.latestVersion}',
                        color: Colors.greenAccent,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Platform asset badge
                Row(
                  children: [
                    const Icon(Icons.devices_rounded, size: 14, color: Colors.grey),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        asset != null
                            ? '${AppVersionService.currentPlatformLabel}: ${asset.name}'
                            : '${AppVersionService.currentPlatformLabel} (via GitHub Releases)',
                        style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),

                if (widget.checkResult.releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    "What's New",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxHeight: 160),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.black.withValues(alpha: 0.25) : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        widget.checkResult.releaseNotes,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.4,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 10),
                  Text(
                    widget.checkResult.message,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],

                // Download progress section
                if (_isDownloading) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const PulseLoading(size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _statusText ?? 'Downloading...',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (_progress != null)
                        Text(
                          '${(_progress! * 100).toStringAsFixed(0)}%',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppColors.primary),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: _progress,
                      minHeight: 6,
                      backgroundColor: isDark ? Colors.white12 : Colors.black12,
                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                    ),
                  ),
                  if (_receivedBytes > 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      _totalBytes > 0
                          ? '${_formatBytes(_receivedBytes)} / ${_formatBytes(_totalBytes)}'
                          : _formatBytes(_receivedBytes),
                      style: TextStyle(fontSize: 10.5, color: isDark ? Colors.white54 : Colors.black45),
                    ),
                  ],
                ],

                if (_successText != null) ...[
                  const SizedBox(height: 12),
                  _FeedbackBanner(
                    icon: Icons.check_circle_outline,
                    color: Colors.greenAccent,
                    text: _successText!,
                  ),
                ],

                if (_errorText != null) ...[
                  const SizedBox(height: 12),
                  _FeedbackBanner(
                    icon: Icons.error_outline,
                    color: Colors.redAccent,
                    text: _errorText!,
                  ),
                ],
              ],
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        actions: [
          if (_isDownloading)
            TextButton(
              onPressed: () => setState(() => _cancelled = true),
              child: const Text('Cancel Download', style: TextStyle(color: Colors.redAccent)),
            )
          else ...[
            if (!widget.isForced)
              TextButton(
                onPressed: () async {
                  await AppVersionService.dismissOptionalUpdate(widget.checkResult.latestVersion);
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Later'),
              ),
            TextButton.icon(
              onPressed: () => AppVersionService.openReleaseUrl(widget.checkResult.releaseUrl),
              icon: const Icon(Icons.open_in_new, size: 15),
              label: const Text('Browser'),
            ),
            ElevatedButton.icon(
              onPressed: _startUpdate,
              style: ElevatedButton.styleFrom(
                backgroundColor: widget.isForced ? Colors.redAccent : AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: Icon(
                widget.checkResult.canDirectDownload ? Icons.download_rounded : Icons.open_in_browser_rounded,
                size: 18,
              ),
              label: Text(_primaryActionLabel, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
            ),
          ],
        ],
      ),
    );
  }
}

class _VersionPill extends StatelessWidget {
  final String label;
  final String version;
  final Color color;

  const _VersionPill({
    required this.label,
    required this.version,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(label, style: const TextStyle(fontSize: 10.5, color: Colors.grey)),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Text(
            version,
            style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12.5),
          ),
        ),
      ],
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _FeedbackBanner({
    required this.icon,
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: color, fontSize: 11.5, height: 1.35)),
          ),
        ],
      ),
    );
  }
}
