# Change log: Split APKs use the same versionCode as the App Bundle

Implements plan: [plans/20261126_105750_split_apk_same_version_code.md](../plans/20261126_105750_split_apk_same_version_code.md)

## Why

`flutter build apk --split-per-abi` added +1000 / +2000 / +4000 to the build number, but the App
Bundle did not (2.8.6+33: bundle 33, split APKs 1033 / 2033 / 4033). A phone with a direct APK
would see every later Play build as older and never update. The only way out was to uninstall,
which deletes the app's private data.

## What changed

- `android/gradle.properties`: added `force-version-code-ignoring-abi=true` with a short comment.
  This is the Flutter Gradle plugin's own switch (Flutter 3.47.0 and later; the project pins
  3.47.6). Every split APK now gets the plain `pubspec.yaml` build number.
- `docs/release_process.md`:
  - §3 Versioning Policy: the bundle and every split APK share the same `versionCode`.
  - §9 Android Release Steps: a note after the build commands, with an `aapt2 dump badging`
    command to check each APK. (The plan called this "§11 build steps"; the commands are in §9.)
  - §8 Release Checklist (Store Readiness): new item "Split APK version code equals the
    `pubspec.yaml` build number — no 1000/2000/4000 added".
  - §12 Distribution Channels: a paragraph that explains the reason.

## Not changed

- No Dart code, ARB files, tests or dependencies.
- `docs/guidelines/` (read-only submodule): the plan holds suggested text for the shared
  guidelines, to be added in that repository separately.
- The private, gitignored Play publishing notes still describe the old offset codes.

## Security impact

Build config only. No permission, network, storage, signing or dependency change.

## Verification

Not built yet. To be checked after the next build: `aapt2 dump badging` on each split APK and a
decode of the App Bundle manifest must show the same `versionCode` and `versionName`.
