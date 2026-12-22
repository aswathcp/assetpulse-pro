# Changelog

All notable changes to **AssetPulse Pro** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.6.0] - 2026-12-22

### Added
- **GitHub Releases OTA Auto-Update System**:
  - Automatic startup check against `https://api.github.com/repos/aswathcp/assetpulse-pro/releases/latest` combined with Firestore minimum-version enforcement.
  - Reusable `UpdateAvailableDialog` with version badges, published date, scrollable release notes, streaming download progress, cancellation, and browser fallback.
  - Upgraded `AppUpdateRequiredPage` to support direct download & install of the latest GitHub Release binary instead of offline manual instructions.
  - Platform-aware asset selection and installation across **Android** (`.apk` installer), **Windows** (`.exe`/`.msix`/`.msi`/`.zip`), **macOS** (`.dmg`/`.pkg`/`.zip`), **Linux** (`.AppImage`/`.deb`/`.rpm`/`.tar.gz`), **iOS** (Release page in Safari), and **Web** (release notes + hard-refresh guidance).
  - Manual **Check for Updates** button in Profile & Settings.
  - Optional update dismissal persistence via `SharedPreferences` (forced updates remain non-dismissible).
  - Latest GitHub Release indicator in Admin `AppVersionControlDialog`.
- **Android OTA Permissions**: Added `INTERNET` and `REQUEST_INSTALL_PACKAGES` to `android/app/src/main/AndroidManifest.xml`.
- **GitHub Actions Multi-Platform Release Workflow**: Added `.github/workflows/release.yml` to build and publish Android, Web, Linux, Windows, macOS, and unsigned iOS artifacts on every `v*` tag push or manual dispatch.
- **Expanded Log Filters**: Added Master Equipment / Area, Sub-Asset / Component, ODC Root-Cause Status & Object (Fault Logs), and Pending Follow-Up Only (General Work Logs) to `log_filter_sheet.dart`, `log_fault_page.dart`, and `gen_work_log_page.dart`.
- **Documentation**: Rewrote `README.md` with full feature set, OTA architecture, build/deploy instructions, and CI/CD release guide. Added `CHANGELOG.md`.

### Changed
- Replaced `CircularProgressIndicator` and `LinearProgressIndicator` on Save, AI Auto-Fill, AI Extract, and sub-asset loading states in `add_fault_log_page.dart` and `add_gen_work_log_page.dart` with `PulseLoading` wrapped in `AnimatedSwitcher`.
- Removed automatic client-side mutation of Firestore `min_supported_version` in `AppVersionService.checkVersion()` so version gating is controlled explicitly by administrators.

## [2.5.3] - 2026-11-26

### Added
- Best free Gemini model auto-discovery and optimized AI shift log classification.
- Engineer and other personnel selection in Fault Logs with automatic pre-selection of the logged-in user.
- Dedicated filter sheet and active filter chips bar across Fault Logs and General Work Logs dashboards.

### Fixed
- Overflow issues on General Work Log filter chips.
- Android emulator compatibility by disabling Impeller in the debug manifest.
- Migrated UI imports to `material_ui` and resolved all analyzer infos/warnings.
- Upgraded Firebase (`firebase_core` 5.2.0, `firebase_auth` 7.1.0, `cloud_firestore` 7.2.0) and `nfc_manager` 4.4.0.
