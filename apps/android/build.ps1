<#
.SYNOPSIS
Builds the Android app: Rust core, Kotlin bindings, then Gradle.
.DESCRIPTION
Needs the PSC Android package: set COMMONPLACE_PSC_AAR, or put
library-release.aar in <build folder>/psc-aar (docs/PSC_SDK.md).
.EXAMPLE
.\build.ps1                                  # debug APK
.\build.ps1 -Test                            # also lint
.\build.ps1 -DeviceTest -Serial <serial>     # also tests on a phone or emulator
.\build.ps1 -Install -Serial <serial>        # also install the debug APK
#>
[CmdletBinding()]
param(
    [switch] $Test,
    [switch] $A1,
    [switch] $A2,
    [switch] $DeviceTest,
    [switch] $Install,
    [switch] $BackupProbes,
    [string] $Serial = $env:ANDROID_SERIAL
)

. (Join-Path $PSScriptRoot 'env.ps1')

if (($DeviceTest -or $Install) -and -not $Serial) {
    throw 'Pass -Serial, or set ANDROID_SERIAL (see "adb devices").'
}

$pscAar = $env:COMMONPLACE_PSC_AAR
if (-not $pscAar) { $pscAar = Join-Path $BuildDir 'psc-aar/library-release.aar' }
if (-not (Test-Path $pscAar)) { throw "PSC package not found at $pscAar (see docs/PSC_SDK.md)." }

$native = Join-Path $BuildDir 'android/native'
$jniLibs = Join-Path $native 'jniLibs'
$bindings = Join-Path $native 'kotlin'
$env:CARGO_TARGET_DIR = Join-Path $BuildDir 'cargo'

Push-Location (Join-Path $Repository 'core')
try {
    $targets = $Abis | ForEach-Object { '-t', $_ }
    Invoke-Checked 'cargo' (@('ndk') + $targets + @('--platform', "$MinSdk", '-o', $jniLibs,
            'build', '--locked', '--release', '-p', 'commonplace-ffi', '--lib'))
    # Generated from an Android library, whose functions differ from a PC's.
    Invoke-Checked 'cargo' @('run', '--locked', '-p', 'commonplace-ffi', '--features', 'bindgen',
        '--bin', 'commonplace-bindgen', '--', 'generate',
        '--library', (Join-Path $jniLibs "$($Abis[0])/libcommonplace_ffi.so"),
        '--language', 'kotlin', '--no-format', '--out-dir', $bindings)
}
finally {
    Pop-Location
}

# Every variant carries the writing page, so the shared editor is always built.
$editorAssets = Join-Path $BuildDir 'android/editor'
Push-Location (Join-Path $Repository 'editor')
try {
    Invoke-Checked 'npm' @('ci', '--ignore-scripts')
    Invoke-Checked 'node' @('build.mjs', '--android', $editorAssets)
}
finally { Pop-Location }
$editorArgs = @("-Pcommonplace.editorAssets=$editorAssets")
$tasks = @(':app:assembleDebug')
if ($Test) { $tasks += ':app:lintDebug' }
if ($BackupProbes) {
    $tasks += '-Pcommonplace.backupProbes=true', ':app:assembleBackupRules', ':app:assembleBackupOpen'
}
if ($A2) {
    $tasks += ':app:assembleA2'
    if ($Test) { $tasks += ':app:lintA2' }
}
if ($A1) {
    $tasks += ':app:assembleA1'
    if ($Test) { $tasks += ':app:lintA1' }
}
if ($DeviceTest) {
    $env:ANDROID_SERIAL = $Serial
    $tasks += ':app:connectedInstrumentedAndroidTest'
}

$gradle = if ($env:OS -eq 'Windows_NT') { 'gradlew.bat' } else { 'gradlew' }
Invoke-Checked (Join-Path $PSScriptRoot $gradle) (@('-p', $PSScriptRoot,
        "-Pcommonplace.nativeDir=$native", "-Pcommonplace.pscAar=$pscAar",
        "-Pcommonplace.buildDir=$BuildDir") + $editorArgs + $tasks)

$apk = Join-Path $BuildDir 'gradle-build/app/outputs/apk/debug/app-debug.apk'
if ($A1) { $apk = Join-Path $BuildDir 'gradle-build/app/outputs/apk/a1/app-a1.apk' }
if ($A2) { $apk = Join-Path $BuildDir 'gradle-build/app/outputs/apk/a2/app-a2.apk' }
Write-Host "APK: $apk"
if ($Install) {
    Invoke-Checked (Join-Path $Sdk 'platform-tools/adb') @('-s', $Serial, 'install', '-r', $apk)
}
