<#
Run the package's tests inside the Windows guest.

`mise run vm:windows-check` delivers the working tree and then runs this over SSH. It
prints the compiler's version and fails unless it names the release's major and minor, as
mise-tasks/test does: a run with another compiler passes tests it has not earned. Then it
runs `swift test` with the given arguments and exits with Swift's status.
#>

[CmdletBinding()]
param(
    [string]$RepoPath = (Join-Path $env:USERPROFILE "swift-tern-sdk"),
    [Parameter(Mandatory = $true)]
    [string]$SwiftVersion,
    [string[]]$SwiftTestArgs = @()
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

# Rebuild $env:Path from the registry so tools installed after sshd started resolve.
$machine = [Environment]::GetEnvironmentVariable("Path", "Machine")
$user = [Environment]::GetEnvironmentVariable("Path", "User")
$env:Path = (@($machine, $user) | Where-Object { $_ }) -join ";"

Set-Location $RepoPath

# Package.swift makes warnings errors only when this is set (mise.toml sets it on the Mac).
$env:SWIFT_TERN_SDK_WARNINGS_AS_ERRORS = "1"

$floor = ($SwiftVersion -split "\.")[0..1] -join "."
$version = (& swift --version) -join "`n"
Write-Host $version
if ($version -notmatch ("Swift version " + [regex]::Escape($floor) + "\.")) {
    [Console]::Error.WriteLine("error: this run needs Swift $floor, but ``swift`` is not it")
    exit 1
}

$swiftArgs = @("test") + $SwiftTestArgs
Write-Host "==> swift $($swiftArgs -join ' ')"
& swift @swiftArgs
exit $LASTEXITCODE
