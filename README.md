# AssetPulse Pro

**Enterprise Industrial Asset Management, Shift Log & Maintenance Governance Suite**

Built with Flutter & Firebase for heavy industrial plants, steel mills, and automated facilities. Aligned with **ISO 55000 / IEC 60034 / IEEE 43** standards.

---

## Key Features

- **Asset & Hierarchy Management**: Multi-plant/unit hierarchy (`locations` → `panels` → `feeders` → `master_equipments` → `assets`), QR/NFC in-situ scanning, and Excel bulk import with starter workbooks in `Excel Import Sample/`.
- **AI-Assisted Fault & Shift Logs (Schema v2 + Multi-Provider BYOK)**: Supports user-provided keys for **Groq, NVIDIA NIM, OpenRouter, Gemini, Mistral, OpenAI, DeepSeek, Together, and Custom endpoints** (zero hardcoded keys in app code), natural-language shift log extraction, `shiftDate` / `occurredAt` / `restoredAt`, separate `waitingPermit` & `waitingShutdown` pending reasons, multi-engineer/workmen selection, and live Reliability & Delay Analytics.
- **Advanced Shift Checklists (v2)**:
  - **Global Shift Timings**: A-Shift (`07:00–15:00`), B-Shift (`15:00–23:00`), C-Shift (`23:00–07:00`) with midnight-rollover date logic.
  - **Plant Personnel Directory (`plant_personnel`)**: Reusable non-registered staff database (SS, Electrical Engineer, Electrician, Control Room Engineer, Mechanical Engineer, Instrumentation Technician).
  - **Full Manual Builder + JSON Backup**: Create, order (`sortOrder`), geofence, export, and import complete checklists (`Checklist Import Sample/`) with `Numeric`, `Toggle`, `Stepper`, `Personnel`, and `Text` fields, `Warn/Crit` limits, amber/red toggle alerts, multi-condition `AND` rules (`showWhenAll`), and a Space Heater `V / Z` auto-limit calculator.
  - **Smart Field Intelligence**: Last-shift auto-prefill, compact **5-shift mini sparkline & variance**, live Diesel Stock `L / %` bar with max-capacity validation and server persistence, read-only **EV Daily Consumption** auto-calc with missing-day averaging, and **`SET HIGH IDLE`** alerts on CAT DG readiness.
- **Advanced Filtering & Search**: Filter Fault Logs and General Work Logs by Date Range, Shift, Status, Priority, Category, Engineer, Workmen, **Master Equipment**, **Sub-Asset / Component**, **ODC Root-Cause Status & Object**, and **Pending Follow-Up**.
- **Reports & Exports Hub**: Dedicated **Reports** page in Operations for downloading PDF and Excel reports with direct Open / Share / Close actions.
- **Over-the-Air (OTA) GitHub Auto-Update System**: Automatically checks GitHub Releases (`aswathcp/assetpulse-pro`) on startup, prompts users with release notes, downloads the matching platform binary with live progress, and triggers the OS installer.
- **Role-Based Access Control (RBAC)**: Multi-tier roles, approval workflow, biometric app lock, and admin release version gating via Firestore.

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

Pushing a version tag matching `v*` (for example `v2.7.1`) triggers [`.github/workflows/release.yml`](.github/workflows/release.yml), which automatically builds:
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
   git commit -m "chore(release): v2.7.1"
   git tag v2.7.1
   git push origin main --tags
   ```

---

## License

Proprietary — AssetPulse Pro.
