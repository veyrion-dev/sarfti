# صرفتي · Sarfti

Arabic-first, offline expense tracker with payday-cycle budgeting.
Know where your money goes — and how much you can safely spend today.

- **Working name:** «صرفتي» Sarfti (chosen by Ahmed, 2026-12-24).
- **applicationId placeholder:** `dev.ahmed.sarfti` — **must be confirmed
  before the first signed release**; changing it later breaks updates.
- **Status:** v1 source complete locally; see "Verification" below for
  exactly what has and has not been proven. No repository, signing key,
  or release exists yet.

## What v1 does

- Onboarding: currency, payday, opening balances (cash / bank / e-wallet).
- Home: daily **safe-to-spend** from liquid balance minus commitments due
  before next payday minus goal reserves, with a full breakdown sheet.
- Quick add with an exact-decimal calculator keypad (no floating point),
  category (with subcategories), account, date, note; expense / income /
  transfer; edit, swipe-delete with undo.
- Accounts and transfers that never distort expense totals.
- Custom categories with fixed / flexible / savings buckets.
- Category budgets per payday cycle with near-limit alerts, plus a
  fixed/flexible/savings split against cycle income.
- Recurring commitments: bills, subscriptions, installments, gameya
  (savings circles), debts owed and owing — with local reminders and
  one-tap pay/receive that records the transaction.
- Savings goals with monthly-needed guidance and contributions recorded
  as tagged expenses so balances and progress always agree.
- Reports: category breakdown donut, daily trend, 6-month comparison,
  top categories, transactions calendar.
- CSV and Excel (.xls SpreadsheetML) export via the share sheet.
- Encrypted local backup/restore (AES-256-CBC, encrypt-then-MAC,
  PBKDF2-HMAC-SHA256, 120k iterations). Restore fails closed on wrong
  password or tampering.
- Optional PIN lock (PBKDF2-hashed, never stored in plain text) with
  optional biometric unlock; relocks when the app leaves foreground.
- Arabic/English with correct RTL/LTR, Auto/Arabic/English in Settings
  applied instantly and persisted; light/dark themes.
- iPhone-glass floating bottom bar and segmented controls (blur only on
  floating controls, never list cards), sliding indicator, press scale
  0.97 with spring-back, no ripple, bouncing overscroll.
- Money is integer minor units everywhere; charts use doubles only for
  geometry.

Out of scope for v1 (approved): bank linking, automatic SMS reading,
investments, taxes, ads, and all ten phase-2 extras.

## Icon

Original mark designed for Sarfti: a geometric Arabic **ص** whose
baseline sweeps left and curls up into a **pocket holding an amber
coin** — the first letter of «صرفتي» fused with where the money sits.
Cream stroke on deep green, readable at launcher size, no font glyph or
stock shape. Editable sources in `assets/icon/` (SVG full / foreground /
monochrome, `generate_icon.py`, `preview.png`); adaptive icon with
round and monochrome variants in `android/app/src/main/res/`.

## Architecture

```
lib/
  main.dart                 bootstrap: store, reminders, Riverpod scope
  src/
    money.dart              exact money, currencies, calculator evaluator
    models.dart             entities + versioned JSON schema + seed defaults
    logic.dart              payday cycle, safe-to-spend, budgets,
                            recurrence, report aggregation (pure, tested)
    store.dart              atomic JSON document store, encrypted backup,
                            PIN hashing, CSV/Excel export
    controller.dart         ChangeNotifier use-cases via Riverpod
    notifications.dart      reminder reconciliation + budget alerts
    update.dart             manual delta/full update checker (ApkDiffPatch)
    l10n.dart               Arabic/English string table (key-parity tested)
    app.dart                shell, lock gate, onboarding gate, glass nav
    ui/                     theme/glass/motion, charts, screens, editors
test/
  core_test.dart            money, cycle, budgets, recurrence,
                            safe-to-spend, backup crypto, export, l10n
  widget_test.dart          home AR-RTL / EN-LTR, onboarding, quick-add flow
  update_test.dart          update manifest parsing, patch selection/fallback
tools/
  make_update_manifest.py   builds update-manifest.json for a release
```

**Storage choice:** one versioned JSON document in the app-private
directory, written atomically (temp + rename, previous copy kept).
Personal-finance volume is small; this avoids Drift code-generation and
native SQLite plugin risk, and the document doubles as the backup
payload. Persistence sits behind `DataStore`, so swapping in
Drift/SQLite later touches one file. Schema version is checked on load
and restore; future versions are rejected rather than mangled.

**State:** Riverpod (`ChangeNotifierProvider`) per the master skill,
with clock, store and reminders injected for tests.

## Package audit (2026-12-24, versions pinned in pubspec)

| Package | Version | Licence | Why | Risk notes |
|---|---|---|---|---|
| flutter_riverpod | ^3.5.0 | BSD-3 | State management standard | Pure Dart, actively maintained |
| path_provider | ^2.1.7 | BSD-3 | App-private documents dir | Official flutter.dev plugin |
| crypto | ^3.0.8 | BSD-3 | SHA-256/HMAC, PBKDF2 base | Official dart.dev |
| encrypt | ^5.0.3 | BSD-3 | AES-256-CBC backups | Wraps pointycastle; used encrypt-then-MAC |
| local_auth | ^3.0.4 | BSD-3 | Optional biometric unlock | Needs FragmentActivity (set in MainActivity) |
| flutter_local_notifications | ^23.2.0 | BSD-3 | Commitment reminders, budget alerts | Inexact scheduling; no exact-alarm permission |
| timezone | ^0.11.2 | BSD-2 | Scheduled notification times | Data bundled |
| flutter_timezone | ^5.1.1 | BSD-3 | Device IANA timezone for 9am reminders | Small platform plugin |
| share_plus | ^13.3.1 | BSD-3 | Share sheet for exports/backups | — |
| file_picker | ^13.6.3 | MIT | Pick backup file to restore | — |

| ApkDiffPatch (sisong) | v1.8.1 pinned | MIT | Delta APK updates (ZipDiff/ZipPatch/libapkpatch) | Fetched + built in CI, never committed as binaries; upstream is maintained but small — patch failure always falls back to the verified full APK |

No analytics, ads, or tracking. The only network use is the manual
"check for updates" in Settings (INTERNET + REQUEST_INSTALL_PACKAGES,
used solely on that tap to download from GitHub Releases and hand a
verified APK to the system installer). Other permissions: notifications
(requested in context), biometrics (only if the user enables it).

## Build

Flutter 3.50.4 / Dart 3.14.4 (pinned in the CI workflow).

```sh
flutter pub get
dart format lib test
flutter analyze --no-fatal-infos   # material.dart deprecation infos only
flutter test
flutter build apk --release --split-per-abi
```

**Split APKs, one file per architecture** (Ahmed, 2026-12-24):
`sarfti-v<version>-arm64-v8a.apk` (most modern phones, incl. Infinix
HOT 50), `sarfti-v<version>-armeabi-v7a.apk` (older 32-bit),
`sarfti-v<version>-x86_64.apk` (x86_64 devices/emulators).
`--split-per-abi` is the single ABI mechanism — `build.gradle.kts`
deliberately has no `ndk.abiFilters` and no packaging jniLibs excludes.
Each output must be verified from `lib/` inside the final APK to
contain only its own ABI (the CI workflow fails on any leak).

Signing: `android/app/build.gradle.kts` reads `android/key.properties`
when present (gitignored) and falls back to debug signing otherwise.
**No signing key has been generated.** One fixed key per app must be
created and backed up by Ahmed before the first signed delivery;
debug-signed builds are test builds, never releases.

## Delta updates (ApkDiffPatch)

Manual check in Settings only — no background traffic. The checker
fetches `update-manifest.json` from the GitHub Release (URL embedded
at build time via `--dart-define=SARFTI_UPDATE_MANIFEST_URL=...`),
selects the device ABI, and downloads the per-ABI patch only when it
matches the installed versionCode and ABI exactly. The patch hash is
verified, the new APK is reconstructed from the installed APK with
libapkpatch on a background thread, and the result must match the
manifest SHA-256 plus package name, versionCode and signing
certificate before the system installer is offered. Any failure
(network, hash, patch, signature, storage) falls back to the full
APK, verified the same way. Nothing installs silently.

Release pipeline (CI, signed builds only) — normalization is required
for v2/v3-signed APKs so reconstruction is byte-identical:

```sh
# Released APK := apksigner(zipalign(ApkNormalized(apksigner(Apk))))
ApkNormalized app-<abi>-release.apk normalized.apk
zipalign -p -f 4 normalized.apk aligned.apk
apksigner sign --ks upload-keystore.jks --out sarfti-v<version>-<abi>.apk aligned.apk
# Per-ABI patch from the previous release APK of the same ABI:
ZipDiff prev/sarfti-v<old>-<abi>.apk sarfti-v<version>-<abi>.apk sarfti-v<version>-<abi>.patch
ZipPatch prev/sarfti-v<old>-<abi>.apk sarfti-v<version>-<abi>.patch reconstructed.apk
cmp sarfti-v<version>-<abi>.apk reconstructed.apk   # must be identical
python3 tools/make_update_manifest.py --version <version> --base-url <release-url> \
  --abi arm64-v8a:<versionCode>:dist/sarfti-v<version>-arm64-v8a.apk:dist/sarfti-v<version>-arm64-v8a.patch:<prevVersionCode> \
  ... --out dist/update-manifest.json
```

`libapkpatch.so` and `ApkPatch.java` are built/copied in CI from the
pinned upstream source (sisong/ApkDiffPatch v1.8.1, MIT) so no
binaries are committed. Real delta updates require Ahmed's fixed
signing key and the confirmed applicationId; debug-signed builds
prove mechanics only.

## GitHub / updates status (honest)

- `.github/workflows/build-apk.yml` builds split APKs, verifies each
  APK's `lib/` ABI, and on manual runs publishes a GitHub Release with
  all split APKs (+ patches and `update-manifest.json` when signing
  secrets and a previous tag are provided). It **has never run**: no
  repository exists yet, GitHub App repository selection is pending
  Ahmed, and the connector cannot create repositories or workflow
  files (the workflow file may need creating via the GitHub web UI).
- Binary files a UTF-8 snapshot push cannot carry (all regenerable in
  CI): launcher icon PNGs under `android/app/src/main/res/mipmap-*/`,
  `assets/icon/preview.png`, `assets/icon/sarfti_icon_1024.png`,
  `android/gradle/wrapper/gradle-wrapper.jar`.

## Verification (2026-12-24)

Ahmed approved running the downloaded Flutter SDK. Evidence from this
environment (Flutter 3.50.4 / Dart 3.14.4):

- `flutter pub get`: succeeded, `pubspec.lock` generated.
- `dart format lib test`: applied.
- `flutter analyze --no-fatal-infos`: **0 errors, 0 warnings**, 17 info
  notices, all `deprecated_member_use` for `package:flutter/material.dart`
  (Flutter 3.50 deprecates it in favour of material_ui; still supported,
  kept deliberately for now).
- `flutter test`: **36/36 passed** (core 23, widget 4, update 9),
  including regression tests for overdue installments and
  corrupted-store recovery.
- Golden screenshots rendered at 1080x2460 and visually inspected
  (home Arabic RTL light, home English LTR dark, onboarding, quick-add,
  budget, reports, settings) under `build-evidence/` (gitignored).
  Layout/RTL/glass bar correct; glyphs are the test font, so real-font
  rendering still needs the device. Two visual defects found and fixed
  (ListTile ink assertion in cards, budget row text squeeze).
- Crash-cause audit done item-by-item; fixes include a global error
  safety net, load-error recovery that never overwrites a corrupted
  store without explicit user choice, guarded plugin calls, and
  `android:allowBackup="false"`.

**APK build not yet produced locally:** Gradle's daemon needs loopback
TCP, which this environment currently denies to Java processes
("Other TCP connections is turned off"), so `flutter build apk`
cannot run here until Ahmed enables it (Muse settings ->
Permissions -> Direct network protocols -> other_tcp: Ask) — or the
first build happens in GitHub Actions. Consequently no APK has been
verified, installed, or device-proven yet, and the ApkDiffPatch
round-trip (ZipDiff -> patch -> byte-compare) still needs its first
run in CI or after the permission change; the in-app updater logic
and manifest/patch-selection tests are in place, and CI verifies
reconstruction with `cmp` on every signed release.

Device proof on Ahmed's Infinix HOT 50 (X6882, Helio G100, XOS
V14.5.0) — feel, speed, notifications, install, reminders under XOS
background limits — is still pending by definition.
