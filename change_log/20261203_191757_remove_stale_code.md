# Change log — Remove stale code and unused text

Implements plan: [plans/20261203_075357_remove_stale_code.md](../plans/20261203_075357_remove_stale_code.md)
(groups A–G approved; group H kept on purpose).

## Summary

A scan found no unwanted screens: all 34 routes are reachable. It did find stale
code, unused texts and an unused package. These are now removed. Nothing changes for
users.

## What changed

### A. Unused version file and its build step

- Deleted `lib/core/constants/app_version.g.dart` (`kAppVersion` was never read;
  the version comes from `package_info_plus`).
- Deleted `tool/generate_app_version.dart`.
- `android/app/build.gradle.kts`: the `generateBuildMetadata` task now runs only
  `tool/generate_build_date.dart`. Removed the version script input, the
  `pubspec.yaml` input (only the version script read it) and the version file
  output. Updated the comment.
- `tool/refresh_build_metadata.ps1`: runs only the build-date script.

### B–D. Unused providers and getters

- `lib/features/printer/presentation/providers.dart`: removed
  `printingAvailableProvider`.
- `lib/features/reading/presentation/providers.dart`: removed
  `readingVelocityProvider` and the two imports it alone needed.
- `lib/features/reading/domain/tts_state.dart`: removed `TtsStatus.malayalamUsable`
  and `TtsStatus.canSpeak`.

### E. Unused `canWriteTextToPdf` path

- `lib/features/printer/data/pdf_builder_service.dart`: removed `canWriteText`.
- `lib/core/platform/pdfbox_channel.dart`: removed `canWriteTextToPdf`.
- `android/app/src/main/kotlin/in/sreerajp/pdfapp/PdfBoxHandler.kt`: removed the
  `"canWriteTextToPdf"` branch.
- `test/features/printer/data/pdf_builder_service_test.dart`: removed its test group.

### F. 41 unused text keys

- Removed the 41 keys listed in the plan from `lib/l10n/app_en.arb` (with their
  `@key` entries), `lib/l10n/app_ml.arb` and `lib/l10n/app_sa.arb`. Each file now
  has 1004 keys. Only lines were removed; every other entry is unchanged (checked
  by parsing each file before and after).
- Regenerated `lib/l10n/app_localizations*.dart` with `flutter gen-l10n`.
- `test/l10n/translation_parity_test.dart`: removed `labelReadingSpeed` from the
  "same as English" allow-list.

### G. Unused package

- `pubspec.yaml`: removed `cupertino_icons`; `pubspec.lock` updated by
  `flutter pub get`.
- `docs/dependencies.md`: removed its row.

### Other

- `CHANGELOG.md`: one "Internal" cleanup line under Unreleased.

## Not changed (on purpose)

- Group H (code used only by tests): `ScriptDetector.hasComplexScript`,
  `AnnotationDao.byPage`, `PdfSignature.hasNote`, `SignatureTrustEvaluator.summaryOf`.
- `AppFlavorConfig` getters from the shared engineering standard §5.2.
- Old plans and change logs that mention the version file.

## Security impact

Smaller surface: one platform-channel method and one package removed. Nothing
added. No permission, storage, network or crypto change.

## Checks

- `dart format .`: 0 files changed.
- `flutter analyze`: no issues.
- `flutter test`: all 723 tests pass.
- Re-scan: no unused ARB keys left; no references to any removed symbol.
- Not yet run: an Android build to prove the edited Gradle task works. Suggested:
  `flutter build apk --flavor dev --debug`, then `android\gradlew --stop`.

## Translation review

No new or changed translations (keys were only removed), so no native-reader
review is needed.
