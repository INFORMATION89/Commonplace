<#
.SYNOPSIS
Runs the Rust core's tests on a connected Android phone or emulator.
.DESCRIPTION
Pushes the test programs to a folder of their own under /data/local/tmp, runs
them there with synthetic files only, and removes that folder again.
Programs started this way run as the adb shell user, not inside an app; the
app's instrumented tests cover the app's own storage and restrictions.
.EXAMPLE
.\test-core-on-device.ps1 -Serial emulator-5554
#>
[CmdletBinding()]
param([string] $Serial = $env:ANDROID_SERIAL)

. (Join-Path $PSScriptRoot 'env.ps1')

$adb = Join-Path $Sdk 'platform-tools/adb'
if (-not $Serial) { throw 'Pass -Serial, or set ANDROID_SERIAL (see "adb devices").' }

function Invoke-Adb([string[]] $Arguments) { Invoke-Checked $adb (@('-s', $Serial) + $Arguments) }

# A device that has just finished booting can answer nothing for a moment (seen on API 26 in CI): ask again a few
# times, then stop with a message that says what was wrong instead of failing on an empty answer.
$abi = ''
for ($try = 0; $try -lt 10 -and -not $abi; $try++) {
    if ($try -gt 0) { Start-Sleep -Seconds 3 }
    $abi = [string]((& $adb -s $Serial shell getprop ro.product.cpu.abi) -join '').Trim()
}
if (-not $abi) { throw "Device $Serial did not report its processor type after 10 tries." }
if ($Abis -notcontains $abi) { throw "Unsupported device ABI '$abi'." }
$rustTarget = @{ 'arm64-v8a' = 'aarch64-linux-android'; 'x86_64' = 'x86_64-linux-android' }[$abi]

# A target folder of its own, so only current test programs are found.
$env:CARGO_TARGET_DIR = Join-Path $BuildDir 'cargo-device-tests'
Push-Location (Join-Path $Repository 'core')
try {
    Invoke-Checked 'cargo' @('ndk', '-t', $abi, '--platform', "$MinSdk",
        'test', '--no-run', '--locked', '-p', 'commonplace-core')
}
finally {
    Pop-Location
}

$names = @('commonplace_core') + @(Get-ChildItem (Join-Path $Repository 'core/crates/commonplace-core/tests') -Filter '*.rs' |
        ForEach-Object { $_.BaseName })
$programs = foreach ($name in $names) {
    $found = Get-ChildItem (Join-Path $env:CARGO_TARGET_DIR "$rustTarget/debug") -Recurse -File |
        Where-Object { $_.Name -match "^$name-[0-9a-f]{16}$" } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    if (-not $found) { throw "No test program was built for '$name'." }
    $found
}

$remote = '/data/local/tmp/commonplace-core-tests'
$clean = "if [ -d $remote ]; then rm -r $remote; fi"
Invoke-Adb @('shell', $clean)
$failed = @()
try {
    Invoke-Adb @('shell', "mkdir -p $remote/tmp $remote/fixtures")
    foreach ($file in Get-ChildItem (Join-Path $Repository 'fixtures/vaults/edge-cases') -File) {
        Invoke-Adb @('push', $file.FullName, "$remote/fixtures/$($file.Name)")
    }
    foreach ($program in $programs) {
        Invoke-Adb @('push', $program.FullName, "$remote/$($program.Name)")
        $run = "cd $remote && chmod 700 $($program.Name) && " +
        "TMPDIR=$remote/tmp COMMONPLACE_FIXTURES=$remote/fixtures ./$($program.Name)"
        Write-Host "--- $($program.Name)"
        & $adb -s $Serial shell $run
        if ($LASTEXITCODE -ne 0) { $failed += $program.Name }
    }
}
finally {
    & $adb -s $Serial shell $clean
}

if ($failed) { throw "Failed on the device: $($failed -join ', ')" }
Write-Host "All $($programs.Count) core test programs passed on $Serial ($abi)."
