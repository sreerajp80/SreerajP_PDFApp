# Release build script with SHA-256 checksums

**Status:** completed

## The issue

Release builds are run by hand today (`docs/release_process.md` §9). After each build the output
files are renamed by hand (for example `SreerajP_PDFApp-arm64-v2.8.6_33-prod-release.apk`). Two
problems:

- `flutter build apk` writes a `<apk>.sha1` next to each APK. SHA-1 is weak and old; users who
  download the APK directly should get a SHA-256 checksum. Flutter has no SHA-256 option.
- `flutter build appbundle` writes no checksum at all.
- Renaming by hand is slow and easy to get wrong (wrong version, stale file from an old build).

Flutter writes the `.sha1` file **after** Gradle finishes (`flutter_tools/lib/src/android/gradle.dart`,
"Generate sha1 for every generated APKs"). So a Gradle task cannot remove or replace it. The work
must be done by a script that runs after `flutter build`.

## Facts checked against this project

| Item | Value in this project |
|---|---|
| Flutter SDK | 3.50.1 (Dart 3.14.0) |
| Flavors (`android/app/build.gradle.kts`) | `dev`, `prod` — production flavor is `prod` |
| Version (`pubspec.yaml`) | `version: 2.8.8+35` (has a `+build` part) |
| Submodules (`.gitmodules`) | only `docs/guidelines` — not touched |
| Release doc | `docs/release_process.md` (exists) |
| ABI version codes | all split APKs share one `versionCode` (`force-version-code-ignoring-abi=true`) — the script does not change this |

Output names, checked in the Flutter SDK source **and** in this project's real `build/` folder:

- APK: `build/app/outputs/flutter-apk/app[-<abi>][-<flavor>]-<mode>.apk`
  (`CopyFlutterApksTask.apkFileName` and `listApkPaths` in `gradle.dart` agree; the ABI comes
  **before** the flavor, e.g. `app-arm64-v8a-prod-release.apk`). Note: an older helper in
  `gradle.dart` (`_apkFilesFor`) puts the flavor first, but it is only a fallback search and is
  not what Gradle writes, so the script does not rely on it.
- AAB: `build/app/outputs/bundle/<flavor><Mode>/app-<flavor>-<mode>.aab`
  (e.g. `bundle/prodRelease/app-prod-release.aab`).
- ABIs: `armeabi-v7a`, `arm64-v8a`, `x86_64`.

## Files to change

| File | Change |
|---|---|
| `tool/build_release.ps1` | **New.** The build script. |
| `docs/release_process.md` | Add a "Build script" section; update §6.1 (two symbols folders), §8 checklist, §9 steps, Build Artifact Locations, §14 evidence. Keep the raw `flutter build` commands as "what the script runs with defaults". |
| `README.md` | One line pointing to the script under the build section (only if the README has a release build section). |
| `change_log/<timestamp>_release_build_script_sha256.md` | **New.** Change log after implementing. |

No Dart code, no Gradle file, no ARB file, no submodule file changes.

## The plan for the fix

### Script options

| Option | Values | Default |
|---|---|---|
| `-Name` | base file name, must match `^[A-Za-z0-9._-]+$` | **required** (no app name in the script) |
| `-Target` | `apk`, `aab` | required |
| `-Flavor` | `dev`, `prod` | `prod` |
| `-Mode` | `release`, `profile`, `debug` | `release` |
| `-NoSplit` | switch: one universal APK (no `--split-per-abi`) | off |
| `-NoObfuscate` | switch: leave out `--obfuscate` and `--split-debug-info` | off |
| `-SymbolsDir` | path for `--split-debug-info` | aab: `build/symbols/android-<flavor>-<version>/`; apk: `build/symbols/android-<flavor>-<version>-apk/` |

`<version>` is the full pubspec version, e.g. `2.8.8+35` (same as the folder name the release doc
uses today).

### Steps, in order

1. Find the project root from the script's own folder (`$PSScriptRoot\..`) and work from there,
   so the script works from any current folder.
2. Read `version: x.y.z+n` from `pubspec.yaml`. Stop with a clear message if the line is missing
   or `+n` is missing.
3. Check the options **before** running Flutter, and exit 1 on:
   - `-NoObfuscate` with `-Flavor prod -Mode release` (production releases must be obfuscated);
   - `-SymbolsDir` when the build is not obfuscated (`-NoObfuscate`, or debug mode).
   - In debug mode, drop `--obfuscate` / `--split-debug-info` automatically, with a message.
   - `-NoSplit` with `aab`: print "ignored" and go on.
4. Delete old Flutter-named output first (the exact files this build will produce, plus their
   `.sha1`), so a stale file is never renamed as this build.
5. Run `flutter build apk|appbundle --flavor <f> --<mode> [--split-per-abi] [--obfuscate
   --split-debug-info=<dir>]`. If the exit code is not 0, stop: rename and hash nothing.
6. Check each expected output exists (stop with a clear message if not). Rename each to
   `<Name>-[<abi>-]v<x.y.z>_<n>-<flavor>-<mode>.<apk|aab>`, short ABI names `armeabi`, `arm64`,
   `x86_64`. If a file of that name already exists (rebuild of the same version), replace it and
   say so. The old `.sha256` of that name is replaced too.
7. Delete Flutter's `.sha1` for each APK.
8. Write `<file>.sha256` with `<lower-case hash>  <file name>` and a `\n` line end (two spaces,
   `sha256sum` format), UTF-8 **without BOM**, using `[IO.File]::WriteAllText` with
   `UTF8Encoding($false)`.
9. Print each file with its size and SHA-256, and the symbols folder to archive.
10. In a `finally` block, run `android\gradlew.bat --stop` (global rule: stop Gradle daemons after
    a build).

APK and AAB builds of the same version use **different** symbols folders: they are separate
compiles, and each needs its own symbols to decode crash stack traces.

### Other rules

- Works in Windows PowerShell 5.1 and PowerShell 7 (no `??`, no ternary, no `-AsHashtable`, etc.).
- The script itself writes only inside `build/`. It never reads `android/key.properties` or the
  keystore; Gradle does the signing as before.
- `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'`; the exit code of
  `flutter` is read from `$LASTEXITCODE`.

### Docs (`docs/release_process.md`)

- New "Build script" part: how to run it, options table, the rules (what is refused, what is
  ignored), examples, file names.
- How to check a file: `Get-FileHash <file> -Algorithm SHA256`, or `sha256sum -c <file>.sha256`.
- Archive **both** symbols folders (`android-prod-<version>/` for the AAB and
  `android-prod-<version>-apk/` for the APKs).
- Release checklist item: every APK/AAB has a `.sha256` and no `.sha1`.
- Keep the raw `flutter build` commands, labelled "what the script runs with defaults", and fix
  their APK `--split-debug-info` path to the `-apk` folder so they match the script.

### Testing (no real build)

In a throwaway folder in the scratchpad (never in this repo's `build/`): copy the script to
`repo/tool/`, add `repo/pubspec.yaml` with `version: 2.8.0+38`, and put a stand-in `flutter.cmd`
first on `PATH` that logs its arguments and creates output files with Flutter's exact names (plus
`.sha1` for APKs). Cases:

1. default apk (prod release, split, obfuscated);
2. default aab;
3. non-production debug apk (`-Flavor dev -Mode debug`) — no obfuscation flags, message shown;
4. `-NoSplit` apk — one universal APK;
5. `-NoObfuscate` on `-Flavor dev -Mode release`;
6. custom `-SymbolsDir`;
7. refused: `-NoObfuscate` on prod release → exit 1, flutter not called;
8. refused: `-SymbolsDir` with `-NoObfuscate` → exit 1, flutter not called;
9. missing `-Name` → error;
10. rebuild of the same version → "replacing" message, files correct.

For each: hash in `.sha256` equals `Get-FileHash`, `.sha256` has no BOM, no `.sha1` is left.
Parse-check the script in both PowerShell 5.1 and PowerShell 7. A stand-in `gradlew.bat` is used
so the test does not touch the real Gradle.

`flutter analyze` / `flutter test` are not affected (no Dart change), but will be run to confirm.

## Security impact

Touches the release build process only. No new permission, network use, dependency or platform
code. The script does not read signing secrets; signing stays in Gradle. Checksums let users
check a downloaded APK, which is a small security gain. A known limit: a `.sha256` file published
next to the APK only proves the file was not damaged in transfer; it does not prove who made it
(the APK signature does that).

## Open points / honest downsides

- Release and profile builds of the same flavor and version share one symbols folder. This is
  rarely a problem (profile builds are not shipped), so the plan keeps the requested default.
- `-SymbolsDir` may point outside `build/`; then Flutter (not the script) writes there, because
  you asked for that path.
