# Plan: Split APKs use the same versionCode as the App Bundle

**Status:** completed

## The issue

`flutter build apk --split-per-abi` adds an ABI offset to the build number from `pubspec.yaml`:
+1000 for `armeabi-v7a`, +2000 for `arm64-v8a`, +4000 for `x86_64`. The App Bundle (`.aab`) for
Google Play has no offset.

So the current 2.8.6+33 release gives these version codes:

| File | versionCode |
|---|---|
| App Bundle (Play) | 33 |
| `armeabi-v7a` split APK | 1033 |
| `arm64-v8a` split APK | 2033 |
| `x86_64` split APK | 4033 |

A phone that got a direct split APK (for example code 2033) sees every later Play build (34, 35,
...) as older. Play will not update it. The only way out is to uninstall, which deletes the app's
private data (recent files, bookmarks, annotations, settings).

## What was checked

- **Flutter version.** The project pins Flutter 3.47.6 (CI `flutter-version: 3.47.6`, CLAUDE.md).
  `pubspec.yaml` asks for `>=3.47.0`. The SDK on this machine is newer: 3.50.1.
- **The switch exists.** `force-version-code-ignoring-abi` is in the Flutter Gradle plugin
  (`packages/flutter_tools/gradle/src/main/kotlin/FlutterPluginUtils.kt`, read with
  `project.findProperty(...)`; used in `FlutterPlugin.kt` `configureSplitPerAbiVersionCodes`).
  Git history shows it first shipped in Flutter 3.47.0, so it is in both 3.47.6 and 3.50.1.
  With the switch on, no offset is added and every ABI output gets the normal `versionCode`.
- **How versionCode is set.** `android/app/build.gradle.kts` uses
  `versionCode = flutter.versionCode` and `versionName = flutter.versionName`. There is no
  `onVariants` block that would override the switch.
- **Split APKs are a declared channel.** `docs/PROJECT_PROFILE.md` and `docs/release_process.md` §12
  list "signed split APKs for direct download". Split APKs for 2.8.4 (31), 2.8.5 (32) and 2.8.6 (33)
  exist locally; `aapt2 dump badging` shows codes 1031-1033, 2031-2033 and 4031-4033.
- **Connected phones.** Two phones are connected. Both have `in.sreerajp.pdfapp` at
  versionCode 33 (2.8.6), installer `com.android.vending` (Google Play). One also has the dev
  flavor at 30 (2.8.3-dev). So neither phone has a sideloaded split APK.
- **Were split APKs given to other people?** Not known from the repository. See "Open question".

## The fix

Turn the offset off with Flutter's own Gradle switch. One line of build config.

## Files to change

1. `android/gradle.properties` — add:

   ```properties
   # Give every --split-per-abi APK the same versionCode as the App Bundle (no +1000/+2000/+4000
   # ABI offset). Otherwise a phone with a direct APK sees each Play build as older and never
   # updates. Flutter Gradle plugin switch, available from Flutter 3.47.0.
   force-version-code-ignoring-abi=true
   ```

2. `docs/release_process.md` (this project's own copy, not the submodule):
   - §1 version rules: one line saying split APKs and the bundle share the same `versionCode`
     (the `pubspec.yaml` build number), because of the switch above.
   - §11 build steps, "4. Split APKs for direct download" (bash and PowerShell): a short note that
     all split APKs share the bundle's version code, and how to check it:
     `aapt2 dump badging <apk>` (first line shows `versionCode` and `versionName`).
   - §12 Distribution Channels: a short paragraph with the reason (a higher direct-APK code blocks
     Play updates; uninstalling loses private data).
   - §8 Release Checklist: new item "Split APK version code equals the `pubspec.yaml` build
     number — no 1000/2000/4000 added (checked with `aapt2 dump badging`)."

No Dart code, no ARB files, no tests change. All rules on relative paths and privacy apply to this
plan and the change log.

## Not changed (your choice)

- `play_store_private/PUBLISHING_GUIDE.md` (gitignored, private) has a "Version code note" that
  says split APKs use 1028/4028. After this change that note is out of date. I will not touch it
  unless you ask.
- `README.md` "Build Split-ABI Release APKs" — could get the same one-line note. Not in scope
  unless you want it.

## Note for the shared guidelines (not editing the submodule)

`docs/guidelines/flutter_build_flavors_guide.md` (split APK output section, around "Output files
from `--split-per-abi`") and `flutter_project_engineering_standard.md` §(Android artifacts) do not
mention the ABI version-code offset. Suggested text for you to add in the guidelines repository:

> When an app ships both an App Bundle on Play and `--split-per-abi` APKs, set
> `force-version-code-ignoring-abi=true` in `android/gradle.properties` (Flutter 3.47.0+). Without
> it, split APKs get +1000/+2000/+4000 and a phone with a direct APK never takes a Play update.

## Open question (needs your answer, not a blocker for this change)

Did any split APK (codes 1xxx / 2xxx / 4xxx) ever reach other people (testers, friends, a
download page, GitHub release)?

- **If no:** nothing more to do. Keep `+BUILD` going up by 1.
- **If yes:** those phones stay stuck until the Play build number is above the highest code
  they have. The highest known local code is **4033** (`x86_64`); **2033** for `arm64` phones.
  A one-time jump of the `pubspec.yaml` build number (for example `+4034` or higher) fixes it.
  Version codes can never go down on Play, so pick the jump once. Also, Play can only update
  those phones if Play's **app signing key** is the same key as the release keystore that signed
  the APKs. With Play App Signing, Play normally uses its own key, not the upload key. Compare
  the SHA-256 in Play Console (Setup → App signing → "App signing key certificate") with
  `keytool -printcert -jarfile <apk>`. If they differ, Play cannot update a sideloaded install
  at all, whatever the version code.

## Security impact

Build config only. No permission, network, storage, signing or dependency change. The manifest
only gets a different `versionCode` number in split APKs.

## Testing (after you build)

1. Build the bundle and split APKs (commands given after the change).
2. `aapt2 dump badging` on each split APK: versionCode must equal the build number (34 or
   whatever `pubspec.yaml` says), versionName the same for all.
3. Decode `base/manifest/AndroidManifest.xml` from the `.aab` (protobuf) with a small Python
   script: same versionCode and versionName.
4. File names must match the version inside.
5. Stop Gradle daemons; check no `GradleDaemon` / `KotlinCompileDaemon` process is left.
