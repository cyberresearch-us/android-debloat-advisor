#Requires -Version 5.1
<#
.SYNOPSIS
  Disable one package for Android user 0, or record that it is already disabled.

.DESCRIPTION
  Runs `pm disable-user --user 0`. The APK stays on the device.
  Restore with `pm enable`.

  Refuses package names that will break a phone or a Google TV:
  launcher, Settings, System UI, WebView, Play Services, live TV, TCL system server.

  The TCL Smart TV Pro browser (com.tcl.browser) was disabled on 2026-11-26
  with adb directly, before this script existed. Later the same day the
  browser and YouTube on TV were removed for user 0 with pm uninstall.
  That uninstall is documented in sessions/2026-11-26-tcl-smart-tv-pro.md.
  This script only disables. Re-run with -VerifyOnly to record state.

.PARAMETER Serial
  adb device id. USB serial, or IP:port for wireless debugging.

.PARAMETER Package
  Package name, for example com.tcl.browser.

.PARAMETER VerifyOnly
  Do not change the device. Write the current enabled state to the log.

.PARAMETER Adb
  Full path to adb.exe. Default: adb on PATH, then ..\adb.exe next to this repo.

.PARAMETER LogPath
  Log file to append. Defaults to sessions\<timestamp>-<package>.log.
  *.log is gitignored.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Serial,

    [Parameter(Mandatory = $true)]
    [string]$Package,

    [switch]$VerifyOnly,

    [string]$Adb,

    [string]$LogPath
)

$ErrorActionPreference = "Stop"

if ($Package -notmatch '^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$') {
    throw "Refusing package name '$Package'. Expected a dotted Android package name."
}

$deny = @(
    "android",
    "com.google.android.webview",
    "com.google.android.gms",
    "com.google.android.gsf",
    "com.google.android.permissioncontroller",
    "com.android.systemui",
    "com.android.settings",
    "com.android.launcher3",
    "com.google.android.apps.tv.launcherx",
    "com.tcl.tv",
    "com.tcl.tvinput",
    "com.tcl.android.webview",
    "com.tcl.systemserver",
    "com.android.phone",
    "com.android.server.telecom",
    "com.google.android.networkstack",
    "com.google.android.packageinstaller"
)
if ($deny -contains $Package) {
    throw "Refusing to disable $Package. That package is on the keep list (home screen, settings, WebView, live TV, or Play Services)."
}

function Resolve-AdbPath {
    param([string]$Explicit)
    if ($Explicit) {
        if (-not (Test-Path -LiteralPath $Explicit)) { throw "adb not found at $Explicit" }
        return (Resolve-Path -LiteralPath $Explicit).Path
    }
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $beside = Join-Path (Split-Path -Parent $PSScriptRoot) "..\adb.exe"
    if (Test-Path -LiteralPath $beside) { return (Resolve-Path -LiteralPath $beside).Path }
    throw "adb not found. Pass -Adb with the full path to adb.exe."
}

function Invoke-Adb {
    param([string[]]$AdbArgs)
    $output = & $script:AdbExe @AdbArgs 2>&1
    $code = $LASTEXITCODE
    return [pscustomobject]@{ Code = $code; Text = (($output | Out-String).TrimEnd()) }
}

$AdbExe = Resolve-AdbPath -Explicit $Adb
$root = Split-Path -Parent $PSScriptRoot
if (-not $LogPath) {
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $safePkg = $Package -replace '[^A-Za-z0-9._-]', '_'
    $LogPath = Join-Path $root "sessions\$stamp-$safePkg.log"
}
$logDir = Split-Path -Parent $LogPath
if (-not (Test-Path -LiteralPath $logDir)) {
    New-Item -ItemType Directory -Path $logDir | Out-Null
}

$lines = New-Object System.Collections.Generic.List[string]
function Add-Log([string]$Line) {
    $script:lines.Add($Line)
    Write-Host $Line
}

Add-Log ("=== {0} ===" -f (Get-Date -Format "yyyy-MM-ddTHH:mm:ssK"))
Add-Log ("adb={0}" -f $AdbExe)
$ver = Invoke-Adb -AdbArgs @("version")
Add-Log $ver.Text
Add-Log ("serial={0}" -f $Serial)
Add-Log ("package={0}" -f $Package)
Add-Log ("mode={0}" -f $(if ($VerifyOnly) { "verify-only" } else { "disable-user" }))

$listed = Invoke-Adb -AdbArgs @("devices", "-l")
Add-Log "--- adb devices -l ---"
Add-Log $listed.Text
$escaped = [regex]::Escape($Serial)
$deviceLine = $listed.Text -split "`r?`n" | Where-Object { $_ -match $escaped } | Select-Object -First 1
if (-not $deviceLine) { throw "No adb device matches $Serial. Enable wireless debugging and connect first." }
if ($deviceLine -match "unauthorized") { throw "$Serial is unauthorized. Accept the Allow USB debugging prompt on the device." }
if ($deviceLine -notmatch "\sdevice\s") { throw "$Serial is not in the 'device' state: $deviceLine" }

Add-Log "--- before: pm list packages -d ---"
$beforeDisabled = Invoke-Adb -AdbArgs @("-s", $Serial, "shell", "pm", "list", "packages", "-d")
Add-Log $beforeDisabled.Text

Add-Log "--- before: dumpsys enabled lines ---"
$beforeDump = Invoke-Adb -AdbArgs @("-s", $Serial, "shell", "dumpsys", "package", $Package)
$beforeEnabled = $beforeDump.Text -split "`r?`n" | Where-Object { $_ -match "versionName=|pkgFlags=|enabled=|User 0:" }
Add-Log (($beforeEnabled | Out-String).TrimEnd())

if (-not $VerifyOnly) {
    Add-Log "--- pm disable-user --user 0 ---"
    $disabled = Invoke-Adb -AdbArgs @("-s", $Serial, "shell", "pm", "disable-user", "--user", "0", $Package)
    Add-Log $disabled.Text
    if ($disabled.Code -ne 0 -or $disabled.Text -notmatch "disabled-user") {
        throw "disable-user did not report disabled-user. Output: $($disabled.Text)"
    }
}

Add-Log "--- after: pm list packages -d (match) ---"
$afterDisabled = Invoke-Adb -AdbArgs @("-s", $Serial, "shell", "pm", "list", "packages", "-d")
$match = $afterDisabled.Text -split "`r?`n" | Where-Object { $_ -match [regex]::Escape($Package) }
if ($match) { Add-Log (($match | Out-String).TrimEnd()) } else { Add-Log "(package is not in the disabled list)" }

Add-Log "--- after: dumpsys enabled lines ---"
$afterDump = Invoke-Adb -AdbArgs @("-s", $Serial, "shell", "dumpsys", "package", $Package)
$afterEnabled = $afterDump.Text -split "`r?`n" | Where-Object { $_ -match "versionName=|pkgFlags=|enabled=|User 0:" }
Add-Log (($afterEnabled | Out-String).TrimEnd())

Add-Log "--- restore ---"
Add-Log ("adb -s {0} shell pm enable {1}" -f $Serial, $Package)

if (-not $VerifyOnly -and -not $match) {
    throw "Package $Package was not listed by pm list packages -d after disable-user."
}

Add-Content -LiteralPath $LogPath -Value ($lines -join "`r`n") -Encoding utf8
Add-Content -LiteralPath $LogPath -Value "`r`n" -Encoding utf8
Write-Host ("Log appended: {0}" -f $LogPath)
