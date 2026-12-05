# Remove stale code and unused text

**Status:** completed

Approved for groups A–G. Group H is kept (not removed).

## The issue

The request was to remove unwanted screens and stale code.

A full scan of the app found:

- **No unwanted screens.** All 34 routes in `lib/app/routing/app_router.dart` are
  opened from somewhere in the app, and every screen file is used. Nothing to
  remove here.
- **Some stale code.** A generated file that nothing reads, two Riverpod providers
  that nothing watches, two getters nothing calls, a platform-channel method that
  nothing calls, 41 text keys that no screen shows, and one unused package.

How the scan was done: every `AppRoute` value was searched for outside the router;
every `lib/` file was checked for at least one importer; every top-level class,
function and provider, and every class method and getter, was searched for outside
its own line; every ARB key was searched for in `lib/` (outside the generated
localization files); every Kotlin channel method name was searched for in Dart;
every `pubspec.yaml` dependency was searched for as a `package:` import.

## What will be removed

### A. `kAppVersion` — a generated file nothing reads

The app shows its version through `package_info_plus` (`ConfigService`). The
`kAppVersion` constant is written on every Android build but never used.
(`kBuildDate` in `build_date.g.dart` **is** used by the About screen and stays.)

- Delete `lib/core/constants/app_version.g.dart`.
- Delete `tool/generate_app_version.dart`.
- `android/app/build.gradle.kts`: the `generateBuildMetadata` task runs only
  `tool/generate_build_date.dart`; drop the `generate_app_version.dart` input and the
  `app_version.g.dart` output.
- `tool/refresh_build_metadata.ps1`: drop the `generate_app_version.dart` line and
  fix its comment.

### B. `printingAvailableProvider` — never watched

`lib/features/printer/presentation/providers.dart`. The print sheet asks
`printServiceProvider.isAvailable()` directly, so this provider is unused.
`PrintService.isAvailable()` stays (it is used).

### C. `readingVelocityProvider` — never watched

`lib/features/reading/presentation/providers.dart`. The viewer makes its own
`ReadingVelocityService`, so this provider is unused. Any import that becomes
unused after this is removed too. The reading-speed feature itself is not touched.

### D. Two `TtsStatus` getters nobody calls

`lib/features/reading/domain/tts_state.dart`: `malayalamUsable` and `canSpeak`.

### E. The `canWriteTextToPdf` path — called by nobody

`PdfBuilderService.canWriteText` → `PdfBoxChannel.canWriteTextToPdf` → Kotlin
`"canWriteTextToPdf"` branch. No screen calls it, and the Kotlin side only returns
`text.isNotBlank()`, so it never really checked anything.

- `lib/features/printer/data/pdf_builder_service.dart`: remove `canWriteText`.
- `lib/core/platform/pdfbox_channel.dart`: remove `canWriteTextToPdf`.
- `android/app/src/main/kotlin/in/sreerajp/pdfapp/PdfBoxHandler.kt`: remove the
  `"canWriteTextToPdf"` branch.
- `test/features/printer/data/pdf_builder_service_test.dart`: remove the
  `PdfBuilderService.canWriteText` test group.

### F. 41 text keys that no screen shows

Remove each key (and its `@key` entry) from `lib/l10n/app_en.arb`,
`lib/l10n/app_ml.arb` and `lib/l10n/app_sa.arb`, then run `flutter gen-l10n` (this
rewrites the `lib/l10n/app_localizations*.dart` files).

`bodyHomeEmpty`, `labelSettingsTheme`, `labelOpenAbout`, `labelZoomIn`,
`labelZoomOut`, `labelLoadingPdf`, `descSearchLimitReached`,
`tooltipSearchOptions`, `labelSearchOptionStrict`,
`labelSearchOptionIgnoreAccents`, `descSearchOptionSandhi`,
`labelSearchOptionPhonetic`, `labelSettingsReadAloud`, `descExtractionSuccess`,
`labelFieldsNameHeader`, `labelFieldsValueHeader`, `descTrustStoreInvalidFile`,
`descThemeModeSubtitle`, `descTypography`, `labelResetToDefault`,
`descPermPrintServiceReason`, `titlePermOffline`, `descPermOfflineReason`,
`descLanguageSubtitle`, `descDefaultPageLayoutSubtitle`,
`descDoubleTapZoomSubtitle`, `descTtsSettingsSubtitle`,
`descDefaultPaperSizeSubtitle`, `descDefaultColorModeSubtitle`,
`descDefaultOrientationSubtitle`, `titleSecuritySettings`,
`descSecuritySettingsSubtitle`, `descAutoVerifySignaturesSubtitle`,
`descPermPrintServiceWhatItAchieves`, `descPermOfflineWhatItAchieves`,
`titleReadingVelocity`, `descReadingVelocitySubtitle`, `labelReadingSpeed`,
`labelReadingTimeLessMinute`, `titleMalayalamHelper`,
`labelMalayalamKeypadTabTranslit`.

- `test/l10n/translation_parity_test.dart`: drop `labelReadingSpeed` from the
  "same as English" allow-list, since the key will be gone.

### G. The `cupertino_icons` package — never imported

The app is Android-only and uses no `CupertinoIcons`. (`cupertino_ui` is a
different package and **is** used; it stays.)

- `pubspec.yaml`: remove `cupertino_icons`, then `flutter pub get` (updates
  `pubspec.lock`).
- `docs/dependencies.md`: remove its row.

### H. (Optional — your choice) Code used only by tests

These are not used by the app, only by their own tests:

| Item | File |
|---|---|
| `ScriptDetector.hasComplexScript` | `lib/core/search/script_detector.dart` |
| `AnnotationDao.byPage` | `lib/features/annotation/data/annotation_dao.dart` |
| `PdfSignature.hasNote` | `lib/features/signature/domain/pdf_signature.dart` |
| `SignatureTrustEvaluator.summaryOf` | `lib/features/signature/domain/signature_trust_evaluator.dart` |

My view: **keep them**. They are small, tested, and `summaryOf` holds a real trust
rule ("a file is only as good as its worst signature") in a 100%-coverage area that
a future "whole document" badge would need. Removing them saves little. If you want
them gone, I will remove each one with its tests.

## What will NOT be removed (and why)

- **Any screen.** All are reachable.
- **`AppFlavorConfig` getters** `isProd`, `nameSuffix`, `showEnvironmentBanner`,
  `enableVerboseLogging` (`lib/app/config/app_flavor_config.dart`). They are unused
  today, but they are the standard shape from the shared engineering standard §5.2.
  Removing them would make this app differ from the guideline. Note for the user:
  `enableVerboseLogging` is not wired to `AppLogger`; that is a possible later
  task, not part of this cleanup.
- **Old plans and change logs** that mention `app_version.g.dart`. They are history
  and stay as they were written.
- **The `docs/guidelines/` submodule.** Not touched.

## Files to change

- `lib/core/constants/app_version.g.dart` (delete)
- `tool/generate_app_version.dart` (delete)
- `tool/refresh_build_metadata.ps1`
- `android/app/build.gradle.kts`
- `android/app/src/main/kotlin/in/sreerajp/pdfapp/PdfBoxHandler.kt`
- `lib/core/platform/pdfbox_channel.dart`
- `lib/features/printer/data/pdf_builder_service.dart`
- `lib/features/printer/presentation/providers.dart`
- `lib/features/reading/presentation/providers.dart`
- `lib/features/reading/domain/tts_state.dart`
- `lib/l10n/app_en.arb`, `lib/l10n/app_ml.arb`, `lib/l10n/app_sa.arb`
- `lib/l10n/app_localizations*.dart` (regenerated by `flutter gen-l10n`)
- `test/features/printer/data/pdf_builder_service_test.dart`
- `test/l10n/translation_parity_test.dart`
- `pubspec.yaml`, `pubspec.lock`
- `docs/dependencies.md`
- `CHANGELOG.md` (one short "Internal cleanup" line)
- Group H files only if you choose to include it.

## Security impact

Touches the platform folder (`android/`) and dependencies. Net effect is smaller:
one platform-channel method and one package are removed, nothing is added, and no
permission, storage, network or crypto code changes.

## Checks after the change

1. `flutter gen-l10n`, `dart format .`, `flutter analyze` (0 issues),
   `flutter test` (all pass).
2. A dev build to prove the Gradle task still works (user runs it):
   `flutter build apk --flavor dev --debug`, then `android\gradlew --stop` and a
   check that no Gradle or Kotlin daemon is left.
3. Re-run the unused-key and unused-symbol scans; they should find nothing new.

## Note on the working tree

The working tree already has uncommitted changes from the two earlier plans
(library redesign and reading position), including the three ARB files. It is best
to commit those first, so this cleanup is a separate, easy-to-review commit.
