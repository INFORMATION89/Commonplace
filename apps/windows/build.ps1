<#
.SYNOPSIS
Builds the Windows app: Rust core, C# bindings, then the .NET projects.
.EXAMPLE
.\build.ps1            # build
.\build.ps1 -Test      # build and run the app tests
.\build.ps1 -Run       # build and start the app
#>
[CmdletBinding()]
param(
    [ValidateSet('Debug', 'Release')] [string] $Configuration = 'Release',
    [ValidateSet('x64', 'arm64')] [string] $Architecture = 'x64',
    [switch] $Test,
    [switch] $Run
)

$ErrorActionPreference = 'Stop'

# uniffi-bindgen-cs v0.10.0+v0.29.4, matching the uniffi version in core/Cargo.toml.
$generatorRepository = 'https://github.com/NordSecurity/uniffi-bindgen-cs'
$generatorRevision = 'e4f18be96ca812571fd85fc39555646158b06b9c'

function Invoke-Checked([string] $Command, [string[]] $Arguments) {
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed with exit code $LASTEXITCODE" }
}

$repository = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
# The same folder Directory.Build.props uses for CommonplaceBuildDir.
$buildDir = Join-Path $env:LOCALAPPDATA 'Commonplace-dev'
$env:CARGO_TARGET_DIR = Join-Path $buildDir 'cargo'

# The PSC package is built from its pinned revision, never downloaded: see README.md.
if (-not $env:COMMONPLACE_PSC_NUGET) { $env:COMMONPLACE_PSC_NUGET = Join-Path $buildDir 'psc-nuget' }
if (-not (Test-Path (Join-Path $env:COMMONPLACE_PSC_NUGET '*.nupkg'))) {
    throw "No PSC package in $env:COMMONPLACE_PSC_NUGET. Build it first (apps\windows\README.md)."
}

$rustTarget = @{ x64 = 'x86_64-pc-windows-msvc'; arm64 = 'aarch64-pc-windows-msvc' }[$Architecture]
$profileFolder = $Configuration.ToLowerInvariant()
$cargoArguments = @('build', '--locked', '-p', 'commonplace-ffi', '--target', $rustTarget)
if ($Configuration -eq 'Release') { $cargoArguments += '--release' }

Push-Location (Join-Path $repository 'core')
$previousFlags = $env:RUSTFLAGS
try {
    # Link the C runtime statically so the app needs no Visual C++ redistributable.
    $env:RUSTFLAGS = '-C target-feature=+crt-static'
    Invoke-Checked 'cargo' $cargoArguments
    $env:RUSTFLAGS = $previousFlags

    $generatorRoot = Join-Path $buildDir "tools\uniffi-bindgen-cs-$($generatorRevision.Substring(0, 12))"
    $generator = Join-Path $generatorRoot 'bin\uniffi-bindgen-cs.exe'
    if (-not (Test-Path $generator)) {
        Invoke-Checked 'cargo' @('install', 'uniffi-bindgen-cs', '--locked',
            '--git', $generatorRepository, '--rev', $generatorRevision, '--root', $generatorRoot)
    }

    $library = Join-Path $env:CARGO_TARGET_DIR "$rustTarget\$profileFolder\commonplace_ffi.dll"
    $bindings = Join-Path $buildDir 'bindings'
    Invoke-Checked $generator @('--library', $library, '--config', 'crates\commonplace-ffi\uniffi.toml',
        '--no-format', '--out-dir', $bindings)

    $native = Join-Path $buildDir "native\win-$Architecture"
    New-Item -ItemType Directory -Force $native | Out-Null
    Copy-Item $library $native -Force
}
finally {
    $env:RUSTFLAGS = $previousFlags
    Pop-Location
}

$properties = @('--configuration', $Configuration, "-p:RuntimeIdentifier=win-$Architecture")
# dotnet finds global.json (the pinned SDK) from the current folder.
Push-Location $PSScriptRoot
try {
    Invoke-Checked 'dotnet' (@('build', 'Commonplace.App\Commonplace.App.csproj') + $properties)
    if ($Test) {
        Invoke-Checked 'dotnet' (@('test', 'Commonplace.Tests\Commonplace.Tests.csproj') + $properties)
    }
    if ($Run) {
        Invoke-Checked 'dotnet' (@('run', '--project', 'Commonplace.App\Commonplace.App.csproj',
            '--no-build') + $properties)
    }
}
finally {
    Pop-Location
}
