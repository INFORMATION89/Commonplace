# Shared by the Android scripts: tool locations and the build folder.
$ErrorActionPreference = 'Stop'

$NdkVersion = '28.2.13676358'
$MinSdk = 26
$Abis = @('arm64-v8a', 'x86_64')

function Invoke-Checked([string] $Command, [string[]] $Arguments) {
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed with exit code $LASTEXITCODE" }
}

$Repository = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path

# Build output stays out of the repository. Set COMMONPLACE_BUILD_DIR to move it.
$BuildDir = $env:COMMONPLACE_BUILD_DIR
if (-not $BuildDir) {
    $base = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME '.cache' }
    $BuildDir = Join-Path $base 'Commonplace-dev'
}

$Sdk = $env:ANDROID_HOME
if (-not $Sdk) { $Sdk = $env:ANDROID_SDK_ROOT }
if (-not $Sdk -and $env:LOCALAPPDATA) { $Sdk = Join-Path $env:LOCALAPPDATA 'Android/Sdk' }
if (-not $Sdk) { throw 'Set ANDROID_HOME to the Android SDK folder.' }
$env:ANDROID_HOME = $Sdk

if (-not $env:ANDROID_NDK_HOME -or -not $env:ANDROID_NDK_HOME.TrimEnd('\', '/').EndsWith($NdkVersion)) {
    $env:ANDROID_NDK_HOME = Join-Path $Sdk "ndk/$NdkVersion"
}
if (-not (Test-Path (Join-Path $env:ANDROID_NDK_HOME 'toolchains/llvm'))) {
    throw "Install Android NDK $NdkVersion, or point ANDROID_NDK_HOME at it."
}
