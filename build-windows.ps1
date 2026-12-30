#Requires -Version 7.3
# Build the Windows CLI with the fork's pinned 256 KiB streaming pipes.
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
if (-not $IsWindows) { throw 'Run this script in PowerShell on Windows x64.' }

# Keep these pins together. Check the Windows pipe sizes before updating Blood.
$revision = '7352f74b360e84a7307298e9c6a71286a68d8a65'
$archiveHash = '4e42c12ddbb149233ca00b55dae03fa7c81228819a3030fb3a746368af73ee35'
$sysrootHash = 'ee6221cee476b69f125af5c3463da21e991b04628ddd45090e524e933fa66292'
$cache = Join-Path $PSScriptRoot "dist/blood-$revision"
$store = Join-Path $cache 'store'
$index = Join-Path $store 'sysroot.k2'
$output = Join-Path $PSScriptRoot 'dist/windows'

$previousStore = $env:BLOOD_STD_STORE
$previousCpu = $env:BLOOD_CPU
Push-Location $PSScriptRoot
try {
    $version = (Select-String -Path package.blood -Pattern 'toolchain: "([^"]+)"').Matches.Groups[1].Value
    if ($version -ne '0.0.24') { throw 'Review the Windows standard library pins for the new toolchain.' }
    if ((blood --version) -notmatch '^blood 0\.0\.24\b') { throw "Install Blood $version and put it on PATH." }
    $env:BLOOD_CPU = 'x86-64'

    if (-not (Test-Path -LiteralPath $index)) {
        New-Item -ItemType Directory -Force -Path $cache | Out-Null
        $archive = Join-Path $cache 'blood.tar.gz'
        curl.exe -fsSL --retry 3 -o $archive "https://codeload.github.com/rippe77/blood/tar.gz/$revision"
        if ((Get-FileHash $archive -Algorithm SHA256).Hash -ne $archiveHash) {
            throw 'Blood source checksum mismatch. Verify the pinned archive before rebuilding.'
        }
        tar.exe -xzf $archive -C $cache --strip-components 1 "blood-$revision/std" "blood-$revision/blood-lint.json" "blood-$revision/LICENSE"
        Set-Content -LiteralPath "$cache/workspace.blood" -Value 'Workspace { members: ["std"] }' -Encoding ascii
        Push-Location $cache
        try {
            $env:BLOOD_STD_STORE = '0'
            blood build --std-store $store
        } finally {
            Pop-Location
        }
    }
    if ((Get-FileHash $index -Algorithm SHA256).Hash -ne $sysrootHash) {
        throw "Unexpected Blood standard library. Check the compiler version and rebuild with a fresh cache at $cache."
    }
    $env:BLOOD_STD_STORE = $store
    Write-Host "Using Blood $version with 256 KiB Windows pipes ($revision)"
    blood pkg fetch
    blood check
    blood test
    New-Item -ItemType Directory -Force -Path $output | Out-Null
    blood build --lto thin -o "$output/reframe360.exe"
    Copy-Item -LiteralPath LICENSE -Destination $output
    Copy-Item -LiteralPath "$cache/LICENSE" -Destination "$output/Blood-LICENSE.txt"
} finally {
    $env:BLOOD_STD_STORE = $previousStore
    $env:BLOOD_CPU = $previousCpu
    Pop-Location
}
