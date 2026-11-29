# Release build script with SHA-256 checksums

Implements plan: [plans/20261128_093028_release_build_script_sha256.md](../plans/20261128_093028_release_build_script_sha256.md)

## What changed

| File | Change |
|---|---|
| `tool/build_release.ps1` | **New.** Builds an APK or App Bundle, renames the outputs, deletes Flutter's `.sha1`, writes a `.sha256` per output, prints sizes and hashes, and stops the Gradle daemons. |
| `docs/release_process.md` | New "Build Script" section (options, rules, examples, file names, how to check a checksum). §6.1, §8, §9, artifact locations and §14 now name two symbols folders (AAB and APK). Release checklist item: every APK/AAB has a `.sha256` and no `.sha1`. Raw `flutter build` commands kept as "what the script runs with defaults", with the APK symbols folder changed to `...-apk/`. |
| `README.md` | Production Release section points to the script; its symbols paths now match the release doc (they used one shared `android-prod/` folder with no version). |

No Dart, Gradle, ARB, or submodule file changed.

## How the script works

- Options: `-Name` (required), `-Target apk|aab` (required), `-Flavor dev|prod` (default
  `prod`), `-Mode release|profile|debug` (default `release`), `-NoSplit`, `-NoObfuscate`,
  `-SymbolsDir`.
- Reads `version: x.y.z+n` from `pubspec.yaml`; stops if `+n` is missing.
- Refuses, before Flutter runs: `-NoObfuscate` on a `prod` release, and `-SymbolsDir` on a build
  that is not obfuscated. Debug mode drops obfuscation automatically. `-NoSplit` is ignored for
  `aab`.
- Deletes old Flutter-named outputs first; stops without renaming or hashing if `flutter build`
  fails.
- Names: `<Name>-[<abi>-]v<x.y.z>_<n>-<flavor>-<mode>.<apk|aab>` (ABIs `armeabi`, `arm64`,
  `x86_64`).
- `.sha256` is `<hash>  <file name>\n`, UTF-8 without BOM, written with `[IO.File]::WriteAllText`.
- Default symbols folders: `build/symbols/android-<flavor>-<version>/` (aab) and
  `build/symbols/android-<flavor>-<version>-apk/` (apk).
- `android\gradlew.bat --stop` runs in a `finally` block.
- The script file is plain ASCII, so Windows PowerShell 5.1 reads it correctly without a BOM.

Flutter output names were checked against the Flutter 3.50.1 SDK (`CopyFlutterApksTask.kt`,
`listApkPaths` and `findBundleFile` in `gradle.dart`) and against real build outputs: the ABI
comes before the flavor (`app-arm64-v8a-prod-release.apk`). The older `_apkFilesFor` helper in
`gradle.dart` uses the other order, but only as a fallback search, so it is not relied on.

## Testing

No real build. In a throwaway scratch folder, with a stand-in `flutter.cmd` (logs its arguments,
creates files with Flutter's exact names, plus `.sha1` for APKs) and a stand-in `gradlew.bat`,
`pubspec.yaml` version `2.8.0+38`. All cases passed in **both** Windows PowerShell 5.1 and
PowerShell 7:

1. default apk; 2. default aab; 3. dev debug apk; 4. `-NoSplit` apk; 4b. `-NoSplit` aab
(ignored); 5. `-NoObfuscate` dev release; 6. custom `-SymbolsDir`; 7. refused `-NoObfuscate` prod
release; 8. refused `-SymbolsDir` with `-NoObfuscate`; 8b. refused `-SymbolsDir` in debug;
9. missing `-Name`; 9b. bad `-Name`; 10. rebuild of the same version; 11. flutter fails (stale
file deleted, nothing renamed, Gradle still stopped); 12. version without `+n`.

Checks in each case: exit code, exact flutter arguments, flutter not called for refused cases,
`.sha256` equals `Get-FileHash`, no BOM, LF line end, no `.sha1` left, no Flutter-named output
left. Parse check: 0 errors in PowerShell 5.1 and 7.

`flutter analyze`: no issues. `flutter test`: all 693 tests passed.

## Not done / follow-up

- A real release build with the script has not been run yet.
- Older hand-renamed outputs in `build/` still have `.sha1` files; the script only cleans the
  files of the version it builds.
