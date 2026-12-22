# AssetPulse Pro

**Enterprise Industrial Asset Management, Shift Log & Maintenance Governance Suite**

Built with Flutter & Firebase for heavy industrial plants, steel mills, and automated facilities. Aligned with **ISO 55000 / IEC 60034 / IEEE 43** standards.

---

## Key Features

- **Asset & Hierarchy Management**: Multi-plant/unit hierarchy, Master Equipment & Sub-Asset tracking, QR/NFC in-situ scanning, and Excel bulk import.
- **AI-Assisted Fault & Shift Logs**: Automatic Gemini free-model discovery, natural-language shift log classification, auto-assignment of dropdown fields, and multi-engineer/workmen tracking.
- **Advanced Filtering & Search**: Filter Fault Logs and General Work Logs by Date Range, Shift, Status, Priority, Category, Engineer, Workmen, **Master Equipment**, **Sub-Asset / Component**, **ODC Root-Cause Status & Object**, and **Pending Follow-Up**.
- **Over-the-Air (OTA) GitHub Auto-Update System**: Automatically checks GitHub Releases (`aswathcp/assetpulse-pro`) on startup, prompts users with release notes, downloads the matching platform binary with live progress, and triggers the OS installer.
- **Role-Based Access Control (RBAC)**: Multi-tier roles, approval workflow, biometric app lock, and admin release version gating via Firestore.
- **PDF & WhatsApp Reporting**: Instant shift handover formatting and printable maintenance reports.

---

## Multi-Platform Auto-Update Architecture

AssetPulse Pro combines **GitHub Releases** (for OTA discovery, changelogs, and binary distribution) with **Firestore** (`system_settings/app_version`, for optional admin-enforced minimum version gating):

| Platform | Asset Selected | Update Behavior |
|---|---|---|
| **Android** | `.apk` | Streams APK with live progress bar and launches the native package installer (`REQUEST_INSTALL_PACKAGES`). |
| **Windows** | `.exe` / `.msix` / `.msi` / `.zip` | Downloads to Downloads folder and launches the installer/archive. |
| **macOS** | `.dmg` / `.pkg` / `.zip` | Downloads to Downloads folder and opens the installer/bundle. |
| **Linux** | `.AppImage` / `.deb` / `.rpm` / `.tar.gz` | Downloads to Downloads folder, marks `.AppImage` executable, and opens it. |
| **iOS** | `.ipa` / Release Page | Opens the GitHub Release page in Safari (iOS restricts direct unsigned in-app installs; use TestFlight/MDM/AltStore). |
| **Web** | Release Notes / Hard Reload | Opens the latest release notes and guides users to hard-refresh (`Ctrl/Cmd + Shift + R`). |

### Key Files
- `lib/core/constants/app_version.dart` — Version constants, GitHub repository URLs, and semantic version comparison helpers.
- `lib/core/services/app_version_service.dart` — Concurrent Firestore + GitHub Releases check, platform asset selector, streaming downloader, installer launcher, and dismissal persistence.
- `lib/core/widgets/update_available_dialog.dart` — Reusable update prompt dialog with version badges, changelog, download progress, cancellation, and browser fallback.
- `lib/features/auth/presentation/pages/app_update_required_page.dart` — Forced-update gate with direct GitHub download & install.
- `lib/features/home/presentation/pages/profile_page.dart` — Manual **Check for Updates** menu action.
- `lib/features/admin/presentation/pages/admin_database_page.dart` — Admin dialog showing Running Build, Latest GitHub Release, Cloud Latest, and Cloud Min Required.

---

## Getting Started

### Prerequisites
- Flutter SDK (`>= 3.8.1`)
- Firebase project configured (`lib/firebase_options.dart`, `android/app/google-services.json`, `firebase.json`)

### Install Dependencies & Run
```bash
flutter pub get
flutter analyze
flutter run
```

---

## Building Locally

```bash
# Android APK
flutter build apk --release

# Web
flutter build web --release

# macOS / Linux / Windows / iOS
flutter build macos --release
flutter build linux --release
flutter build windows --release
flutter build ios --release --no-codesign
```

### Deploy Web to Firebase Hosting
```bash
flutter build web --release
firebase deploy --only hosting
```

---

## Automated GitHub Releases (CI/CD)

Pushing a version tag matching `v*` (for example `v2.6.0`) triggers [`.github/workflows/release.yml`](.github/workflows/release.yml), which automatically builds:
- `AssetPulse-Pro-<tag>-android.apk`
- `AssetPulse-Pro-<tag>-web.zip`
- `AssetPulse-Pro-<tag>-linux.tar.gz`
- `AssetPulse-Pro-<tag>-windows.zip`
- `AssetPulse-Pro-<tag>-macos.zip`
- `AssetPulse-Pro-<tag>-ios-unsigned.ipa`

and publishes them as a GitHub Release with auto-generated release notes.

To cut a new release:
1. Bump `version` in `pubspec.yaml` and `AppVersion.currentVersion` / `buildNumber` in `lib/core/constants/app_version.dart`.
2. Update `CHANGELOG.md`.
3. Commit, tag, and push:
   ```bash
   git add -A
   git commit -m "chore(release): v2.6.0"
   git tag v2.6.0
   git push origin main --tags
   ```

---

## License

Proprietary — AssetPulse Pro.
