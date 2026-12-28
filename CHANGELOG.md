# Changelog

All notable changes to **AssetPulse Pro** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.7.4] - 2026-12-29

### Added
- **Multi-Panel Transformer Targets**: Transformers now support multiple **Secondary Target Panels** (`secondaryTargetPanelIds`) and **Tertiary Target Panels** (`tertiaryTargetPanelIds`) across Firestore, `DATABASE_SCHEMA.md`, Excel templates (comma-separated import/export), Add/Edit searchable multi-select chip pickers, Admin Database search & subtitles, `PowerFlowService`, SLD canvas views, branch selector sheet, and node details sheet. Legacy single-item fields remain synced for backward compatibility.

## [2.7.3] - 2026-12-29

### Added
- **Excel Template Enhancer (`ExcelTemplateEnhancer`)**: All downloaded Excel templates (Master Hierarchy, Assets, Fault Types, ODC Causes, and Checklist imports) now include real Excel Tables (`ListObject` with AutoFilter & striped style), frozen header rows, auto-sized column widths, conditional formatting, and dropdown data validations.
- **Dynamic Table-Name Formulas & Duplicate ID Blocking**: Replaced hardcoded row/cell lookup ranges with dynamic structured Table references (`Tbl_Physical_Areas[id]`, `Tbl_Panel_Rooms[id]`, `Tbl_Panels[id]`, `Tbl_Feeders[id]`, `Tbl__Lookups[...]`), cascading `INDIRECT(...)` dropdowns for `Master Equipment`, and STOP-level duplicate-ID validation (`COUNTIF(Col_<Table>_ID, A2)=1`) across all import sheets.
- **Asset Template Pre-Fill**: Asset Master and individual Asset templates now pre-fill existing Firestore `assets` for the selected Plant/Unit alongside a live `parentEquipment` dropdown.
- **Global vs. Plant/Unit Scope for Fault Types & ODC**: Added scope toggle chips (`Plant/Unit` vs. `Global (All Plants)`) plus `Include Global in Download`, removed the 100-row export cap, and fixed `Unit_ID = GLOBAL` handling on import.

### Fixed
- **Physical Areas (`locations`) `type` Cleanup**: Removed leftover `type` field from `LocationModel`, the `locations` Excel template, `admin_database_page.dart` subtitles, `power_flow_service.dart`, and `add_gen_work_log_page.dart`; hid the empty "Configuration & Details" card on the Add/Edit Physical Areas form.
- **Blank `Sheet1` Bug**: Fixed empty `Sheet1` remaining in `Hierarchy_Master_All_In_One.xlsx`.

## [2.7.2] - 2026-12-28

### Fixed
- **Persistent Android Release Signing**: Configured `android/app/build.gradle.kts` and `.github/workflows/release.yml` to sign APKs using a persistent release keystore from GitHub Secrets (`ANDROID_KEYSTORE_*`), permanently fixing "App not installed" errors on in-place OTA updates. Added `android/key.properties`, `*.jks`, and `*.keystore` to `.gitignore`.
- **First Aid Box & Tools Checking Prefill**: Fixed stepper fields staying at `0` instead of auto-applying the last saved count when opening a new checklist.
- **Hidden / Non-Applicable Fields Cleared**: Added `_clearHiddenFields()` in `DynamicChecklistForm` so switching modes/toggles (e.g. `Starter: VFD → Star-Delta`, `Running → Stopped`, `24V → 12V`) immediately clears hidden values and excludes them from Firestore.

### Changed
- **Smooth Checklist Loading**: Added global `PulseLoading` with `AnimatedSwitcher` while fetching last shift readings so checklists fade in already populated with zero value jumping.

## [2.7.1] - 2026-12-28

### Added
- **Visible Trend Sparkline & Variance Across All Checklists**: Upgraded `_MiniSparklinePainter` and added a bordered `Last: X` + variance badge (`+Δ ▲` / `-Δ ▼` / `±0`) on all numeric and stepper fields (works even with a single previous submission).
- **First Aid Box Minimum Quantity Alerts**: Added `minQty` checks (`Small: 10`, `Medium: 8`, `Large: 5`, `Large burn: 5`, `Cotton wool: 5`, `Eye pads: 5`, `Scissors: 1`, `Leaflets: 1`) with live red **`LOW (Min: X)`** / green **`Normal: ≥ X`** badges.
- **Shift-Restricted Fields (`onlyShifts`)**: EV Charger `EV Charger Consumption (kWh)` and `Daily Consumption (kWh)` now appear and validate only in **A-Shift (`AS`)**.

### Changed
- Renamed **`Mode`** → **`Starter`** (`SS / VFD / Star-Delta`) and **`Auto Mode`** → **`Start Selection`** (`Auto / Manual / Off`) across CTP, RWP, HBS, Fire Hydrant Pumps, and manual templates — both always visible regardless of Running/Stopped.
- Updated **BF1 HBS** to `75 kW` (`0–135 A`) and **BF2 HBS** to `55 kW` (`0–100 A`), both `50 Hz / 900 RPM` sync (`450–895 RPM`).
- Moved **`Pack (20g) potassium permanganate crystals (%)`** into **Solutions & Ointments** as a percentage field (`Normal: ≥ 30%`).
- Renamed checklist submit button from **`SUBMIT LOG`** to **`SUBMIT CHECKLIST`**.

## [2.7.0] - 2026-12-28

### Added
- **Shift Checklists Suite Redesign (v2)**:
  - **Global Shift Timings** (`WorkShiftHelper`): Standardized **A-Shift (07:00–15:00)**, **B-Shift (15:00–23:00)**, and **C-Shift (23:00–07:00)** with midnight-rollover handling across checklists and logs.
  - **Plant Personnel Directory (`plant_personnel`)**: Dedicated CRUD database page for non-registered **Shift Superintendent (SS)**, **Electrical Engineer**, **Electrician**, **Control Room Engineer** (shared across BF1/BF2), **Mechanical Engineer**, and **Instrumentation Technician** (no phone field, optional Employee Code).
  - **Lux-Style Checklist Settings & Help Guide**: Replaced the hardcoded 20-preset banner with a clean **Add Checklist** / **Import JSON** / **Export** layout plus an interactive setup Help Guide bottom sheet.
  - **Redesigned Manual Checklist Builder**: Uncluttered 3-card editor with **`Order #` (`sortOrder`)**, optional **GPS Geofence** (preserving coordinates when toggled off), reorderable fields, and a full-featured `_FieldEditorSheet` supporting `Numeric`, `Toggle`, `Stepper (Qty)`, `Personnel`, and `Text` types, `Group`, `Normal Range`, `Warn/Crit` limits, amber/red toggle alert options, **multi-condition `AND` rules (`showWhenAll`)**, and a **`V / Z` Space Heater Auto-Limit Calculator**.
  - **Smart Form Features (`DynamicChecklistForm`)**: Auto-prefill last stored shift values on new rounds, compact **5-shift mini sparkline + variance**, live **Diesel Stock `L` / `% Full`** bar with max-capacity validation and server persistence (`Main Tank 41,000 L`, `CAT DG-1/2/3 & INTAC 825 L`), read-only auto-calculated **EV Daily Consumption** with missing-day averaging, and **`SET HIGH IDLE`** warning when a CAT DG is kept in `Auto` + `Low Idle`.
  - **Ordered JSON Import/Export Packs**: Added `Checklist Import Sample/VAB_PIPL_Shift_Checklists.json` (19 verified, `sortOrder` 1–19 checklists calibrated from plant specs & nameplate ratings) and `Checklist_Template_Example.json` with verbatim backup/restore of geofencing and coordinates.
- **Fault & General Work Logging Schema v2 + Multi-Provider BYOK AI**:
  - Added `shiftDate`, `occurredAt`, `restoredAt`, separate `PendingReason` values (`waitingPermit` / `waitingShutdown`), hierarchy snapshots, and Reliability & Delay Analytics cards.
  - Removed hardcoded developer API keys; added multi-provider BYOK AI settings (Groq, NVIDIA NIM, OpenRouter, Gemini, Mistral, OpenAI, DeepSeek, Together, Custom) with compact pipe-delimited prompts.
- **Reports & Exports Hub**: Added **Reports** card in Operations tab with PDF/Excel export and direct Open/Share/Close dialog.
- **Database & Excel Import Samples**: Added `Excel Import Sample/` workbooks and fixed unit-scope overwrite bugs across hierarchy/asset imports.

### Changed
- Unified Save & AI processing animations, popups, and result summaries across Fault Log and General Work Log pages.
- Removed PCC Status and Panel Room Observations checklists, keeping one **Final Shift Remarks** field at the end (`sortOrder: 19`).
- Mode selection (`SS` / `VFD` / `Star-Delta`) is always visible on CTP, RWP, and HBS regardless of Running/Stopped; running parameters hide when stopped.
- Split **HT PCC 24V DC Supply & CAT DG Readiness** into its own checklist with dynamic `12V / 24V` battery charger voltage limits.
- Calibrated real plant limits: CTP `280 kW` (`0–470 A`, `1500 sync`), RWP `110 kW` (`0–190 A`, `1500 sync`), HBS `1000 sync` (`500–990 RPM`), `5.5 MVA` transformers (with LV1/LV2/HV windings), Lead-Acid `12V/24V/110V` chargers, and Space Heaters in `A` at `230V / Z`.

### Fixed
- `SearchableSelectionField` validation failing after AI auto-selection (`didUpdateWidget` sync).
- `AlertDialog` intrinsic width crash & disposed `TextEditingController` in AI Settings dialog.
- `ListTile` ink-splash assertion warnings in bottom sheets, floating off-screen `SnackBar`s, `Row` overflow in General Work Log page, and PDF Unicode glyph warnings.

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
