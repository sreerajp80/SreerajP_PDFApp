<#
.SYNOPSIS
    Builds a release APK or App Bundle, renames the output and writes a SHA-256 checksum file.

.DESCRIPTION
    Runs `flutter build apk` or `flutter build appbundle` for this project, then:
      - renames each output to <Name>-[<abi>-]v<x.y.z>_<n>-<flavor>-<mode>.<apk|aab>
      - deletes the .sha1 file Flutter writes next to each APK
      - writes <file>.sha256 in sha256sum format (UTF-8, no BOM)
      - prints each file with its size and SHA-256, and the symbols folder to archive.

    Flutter writes the .sha1 file after Gradle finishes, so this cannot be done in a Gradle task.
    The script writes only inside build/ and never reads android/key.properties or the keystore;
    Gradle does the signing. Works in Windows PowerShell 5.1 and PowerShell 7.
    See docs/release_process.md for the full guide.

.EXAMPLE
    .\tool\build_release.ps1 -Name Folio -Target aab

.EXAMPLE
    .\tool\build_release.ps1 -Name Folio -Target apk

.EXAMPLE
    .\tool\build_release.ps1 -Name Folio -Target apk -Flavor dev -Mode debug -NoSplit
#>
[CmdletBinding()]
param(
    # Base file name for the outputs (letters, digits, '.', '_', '-'). Required.
    [string]$Name,

    # apk = split APKs (direct download), aab = App Bundle (Google Play). Required.
    [ValidateSet('apk', 'aab')]
    [string]$Target,

    # Product flavor from android/app/build.gradle.kts.
    [ValidateSet('dev', 'prod')]
    [string]$Flavor = 'prod',

    [ValidateSet('release', 'profile', 'debug')]
    [string]$Mode = 'release',

    # APK only: build one universal APK instead of one APK per ABI.
    [switch]$NoSplit,

    # Leave out --obfuscate and --split-debug-info. Refused for a prod release.
    [switch]$NoObfuscate,

    # Folder for --split-debug-info. Default: build/symbols/android-<flavor>-<version>[-apk]/
    [string]$SymbolsDir
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# The production flavor: its release builds must always be obfuscated.
$ProductionFlavor = 'prod'

# Flutter ABI name -> short name used in our file names.
$AbiShortNames = [ordered]@{
    'armeabi-v7a' = 'armeabi'
    'arm64-v8a'   = 'arm64'
    'x86_64'      = 'x86_64'
}

function Stop-WithError([string]$Message) {
    Write-Host "ERROR: $Message" -ForegroundColor Red
    exit 1
}

function Format-Size([long]$Bytes) {
    return [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.0} MB', $Bytes / 1MB)
}

# ---------------------------------------------------------------------------
# 1. Check the options (before anything runs).
# ---------------------------------------------------------------------------
if ([string]::IsNullOrWhiteSpace($Name)) {
    Stop-WithError '-Name is required (base file name, e.g. -Name Folio).'
}
if ($Name -notmatch '^[A-Za-z0-9._-]+$') {
    Stop-WithError "-Name '$Name' is not allowed. Use only letters, digits, '.', '_' and '-'."
}
if ([string]::IsNullOrWhiteSpace($Target)) {
    Stop-WithError '-Target is required: apk or aab.'
}
$Target = $Target.ToLowerInvariant()
$Flavor = $Flavor.ToLowerInvariant()
$Mode = $Mode.ToLowerInvariant()

if ($NoObfuscate -and $Flavor -eq $ProductionFlavor -and $Mode -eq 'release') {
    Stop-WithError "-NoObfuscate is refused for a '$ProductionFlavor' release build. Production releases must be obfuscated."
}

$obfuscate = -not $NoObfuscate
if ($Mode -eq 'debug' -and $obfuscate) {
    Write-Host 'Debug mode: --obfuscate and --split-debug-info are left out (Flutter does not obfuscate debug builds).' -ForegroundColor Yellow
    $obfuscate = $false
}

if ($PSBoundParameters.ContainsKey('SymbolsDir') -and -not $obfuscate) {
    Stop-WithError '-SymbolsDir is only used for an obfuscated build. Remove it, or remove -NoObfuscate / use a non-debug mode.'
}

$split = $true
if ($NoSplit) {
    if ($Target -eq 'aab') {
        Write-Host '-NoSplit is ignored for aab (an App Bundle is never split per ABI).' -ForegroundColor Yellow
    } else {
        $split = $false
    }
}
if ($Target -eq 'aab') { $split = $false }

# A custom symbols folder is resolved against the caller's current folder.
$symbolsFull = $null
if ($PSBoundParameters.ContainsKey('SymbolsDir')) {
    if ([string]::IsNullOrWhiteSpace($SymbolsDir)) {
        Stop-WithError '-SymbolsDir must not be empty.'
    }
    $symbolsFull = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($SymbolsDir)
}

# ---------------------------------------------------------------------------
# 2. Read the version from pubspec.yaml.
# ---------------------------------------------------------------------------
$projectRoot = Split-Path -Parent $PSScriptRoot
$pubspecPath = Join-Path $projectRoot 'pubspec.yaml'
if (-not (Test-Path -LiteralPath $pubspecPath)) {
    Stop-WithError "pubspec.yaml not found at '$pubspecPath'."
}
$versionLine = Select-String -LiteralPath $pubspecPath -Pattern '^version:\s*(\S+)\s*$' | Select-Object -First 1
if ($null -eq $versionLine) {
    Stop-WithError "No 'version: x.y.z+n' line found in pubspec.yaml."
}
$fullVersion = $versionLine.Matches[0].Groups[1].Value
if ($fullVersion -notmatch '^(\d+\.\d+\.\d+)\+(\d+)$') {
    Stop-WithError "pubspec.yaml version '$fullVersion' must look like x.y.z+n (the +n build number is required)."
}
$versionName = $Matches[1]
$buildNumber = $Matches[2]

if ($obfuscate -and $null -eq $symbolsFull) {
    $folder = "android-$Flavor-$fullVersion"
    if ($Target -eq 'apk') { $folder = "$folder-apk" }
    $symbolsFull = Join-Path (Join-Path $projectRoot 'build\symbols') $folder
}

# ---------------------------------------------------------------------------
# 3. Work out Flutter's output names and our new names.
# ---------------------------------------------------------------------------
$modeCap = $Mode.Substring(0, 1).ToUpperInvariant() + $Mode.Substring(1)
$outputs = @()   # each: @{ Flutter = full path; NewName = file name }
if ($Target -eq 'apk') {
    $outDir = Join-Path $projectRoot 'build\app\outputs\flutter-apk'
    if ($split) {
        foreach ($abi in $AbiShortNames.Keys) {
            $outputs += @{
                Flutter = Join-Path $outDir "app-$abi-$Flavor-$Mode.apk"
                NewName = "$Name-$($AbiShortNames[$abi])-v${versionName}_${buildNumber}-$Flavor-$Mode.apk"
            }
        }
    } else {
        $outputs += @{
            Flutter = Join-Path $outDir "app-$Flavor-$Mode.apk"
            NewName = "$Name-v${versionName}_${buildNumber}-$Flavor-$Mode.apk"
        }
    }
} else {
    $outDir = Join-Path $projectRoot "build\app\outputs\bundle\$Flavor$modeCap"
    $outputs += @{
        Flutter = Join-Path $outDir "app-$Flavor-$Mode.aab"
        NewName = "$Name-v${versionName}_${buildNumber}-$Flavor-$Mode.aab"
    }
}

# Build the flutter command line.
$command = if ($Target -eq 'apk') { 'apk' } else { 'appbundle' }
$flutterArgs = @('build', $command, '--flavor', $Flavor, "--$Mode")
if ($obfuscate) {
    $flutterArgs += '--obfuscate'
    $flutterArgs += "--split-debug-info=$symbolsFull"
}
if ($split) { $flutterArgs += '--split-per-abi' }

if ($null -eq (Get-Command flutter -ErrorAction SilentlyContinue)) {
    Stop-WithError "'flutter' was not found on PATH."
}

Write-Host "Version : $fullVersion"
Write-Host "Target  : $Target ($Flavor $Mode)"
Write-Host "Command : flutter $($flutterArgs -join ' ')"
Write-Host ''

Push-Location $projectRoot
try {
    # -----------------------------------------------------------------------
    # 4. Delete old Flutter-named output, so a stale file is never renamed.
    # -----------------------------------------------------------------------
    foreach ($o in $outputs) {
        foreach ($p in @($o.Flutter, "$($o.Flutter).sha1")) {
            if (Test-Path -LiteralPath $p) {
                Remove-Item -LiteralPath $p -Force
                Write-Host "Deleted old output: $p"
            }
        }
    }

    # -----------------------------------------------------------------------
    # 5. Run Flutter. Stop on failure: rename and hash nothing.
    # -----------------------------------------------------------------------
    & flutter @flutterArgs
    $flutterExit = $LASTEXITCODE
    if ($flutterExit -ne 0) {
        Stop-WithError "flutter build failed (exit code $flutterExit). Nothing was renamed or hashed."
    }

    foreach ($o in $outputs) {
        if (-not (Test-Path -LiteralPath $o.Flutter)) {
            Stop-WithError "Expected output not found: $($o.Flutter). Nothing was renamed or hashed."
        }
    }

    # -----------------------------------------------------------------------
    # 6-8. Rename, delete .sha1, write .sha256.
    # -----------------------------------------------------------------------
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $results = @()
    foreach ($o in $outputs) {
        $dir = Split-Path -Parent $o.Flutter
        $dest = Join-Path $dir $o.NewName

        if (Test-Path -LiteralPath $dest) {
            Write-Host "Replacing existing file: $($o.NewName)" -ForegroundColor Yellow
            Remove-Item -LiteralPath $dest -Force
        }
        Move-Item -LiteralPath $o.Flutter -Destination $dest

        # Flutter's .sha1 (and any old .sha1 for the new name).
        foreach ($p in @("$($o.Flutter).sha1", "$dest.sha1")) {
            if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
        }

        $hash = (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash.ToLowerInvariant()
        [IO.File]::WriteAllText("$dest.sha256", "$hash  $($o.NewName)`n", $utf8NoBom)

        $results += [pscustomobject]@{
            Path   = $dest
            Size   = (Get-Item -LiteralPath $dest).Length
            Sha256 = $hash
        }
    }

    # -----------------------------------------------------------------------
    # 9. Report.
    # -----------------------------------------------------------------------
    Write-Host ''
    Write-Host 'Build outputs:' -ForegroundColor Green
    foreach ($r in $results) {
        Write-Host "  $($r.Path)"
        Write-Host "    size   : $(Format-Size $r.Size)"
        Write-Host "    sha256 : $($r.Sha256)"
    }
    Write-Host ''
    if ($obfuscate) {
        Write-Host "Archive the debug symbols folder: $symbolsFull" -ForegroundColor Green
    } else {
        Write-Host 'Not obfuscated: there is no debug symbols folder to archive.'
    }
}
finally {
    Pop-Location
    # Global rule: stop the Gradle daemons after a build so they do not hold memory.
    $gradlew = Join-Path $projectRoot 'android\gradlew.bat'
    if (Test-Path -LiteralPath $gradlew) {
        Write-Host ''
        Write-Host 'Stopping Gradle daemons...'
        & $gradlew --stop
    } else {
        Write-Host "WARNING: $gradlew not found; Gradle daemons were not stopped." -ForegroundColor Yellow
    }
}
