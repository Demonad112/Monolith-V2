# SPDX-License-Identifier: AGPL-3.0-only
# Morning soak pull (Gate 4) for Windows. Same output as soak-pull.sh:
# <Out>\<yyyy-MM-dd>\ plus a SOAK_LOG.md row, appended to <Out>\soak-log.md
# (one row per day; night counts up unless -Night is given). Phone on USB
# debugging. Scheduling: monolith/docs/SOAK_SCHEDULE.md.
#
#   powershell -ExecutionPolicy Bypass -File monolith\scripts\soak-pull.ps1 [-Night N] [-Out DIR] [-Setup] [-Once]
#     -Once    for a scheduled run: do nothing if today is already in soak-log.md
#     -Setup   once per phone boot: grows logcat buffers to 16 MB so a night fits
param(
  [string]$Night = "",
  [string]$Out = (Join-Path $HOME "monolith-soak"),
  [switch]$Setup,
  [switch]$Once
)
# Continue, not Stop: Windows PowerShell 5.1 turns adb stderr into terminating errors under Stop.
$ErrorActionPreference = "Continue"
$AppId = "dev.monolith_v2.strap"
$Diag = "/sdcard/Android/data/$AppId/files/monolith/diag"

$day = Get-Date -Format "yyyy-MM-dd"
$soakLog = Join-Path $Out "soak-log.md"
if ($Once -and (Test-Path $soakLog) -and (Select-String -Path $soakLog -Pattern "^\| [^|]* \| $day \|" -Quiet)) {
  Write-Output "$day already pulled ($soakLog)"; exit 0
}

if (-not (Get-Command adb -ErrorAction SilentlyContinue)) { throw "adb not on PATH (Android platform-tools)" }
$state = (& adb get-state 2>$null)
if ($state -ne "device") { throw "No phone: plug in, unlock, accept the USB debugging prompt" }

if ($Setup) { & adb logcat -G 16M; Write-Output "logcat buffers set to 16 MB (until the phone reboots)"; exit 0 }

$dir = Join-Path $Out $day
New-Item -ItemType Directory -Force -Path $dir | Out-Null
function Shell([string]$cmd) { (& adb shell $cmd 2>&1 | Out-String) -replace "`r", "" }
function Save([string]$name, [string]$text) { Set-Content -Path (Join-Path $dir $name) -Value $text -Encoding UTF8 }

& adb pull $Diag "$dir/" 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) { Save "diag-missing.txt" "(no diag folder on the phone yet)" }
Save "exit-info.txt" (Shell "dumpsys activity exit-info $AppId")
$bucket = ((Shell "am get-standby-bucket $AppId").Trim() -split "`n")[-1].Trim()
Save "standby-bucket.txt" $bucket
$idle = (Shell "dumpsys deviceidle whitelist") -split "`n" | Where-Object { $_ -match "monolith" }
Save "deviceidle.txt" ($(if ($idle) { $idle -join "`n" } else { "(not on the deviceidle whitelist)" }))
Save "appops.txt" (Shell "cmd appops get $AppId RUN_ANY_IN_BACKGROUND")
$battery = Shell "dumpsys battery"
Save "phone-battery.txt" $battery
Save "batterystats.txt" (Shell "dumpsys batterystats $AppId")
Save "package.txt" (((Shell "dumpsys package $AppId") -split "`n" | Where-Object { $_ -match "versionName|versionCode|lastUpdateTime" }) -join "`n")
$log = (& adb logcat -d -b main,system,crash -v threadtime 2>$null) | Where-Object { $_ -match "flutter|edge|monolith|AndroidRuntime|FATAL" }
Save "logcat.txt" ($log -join "`n")
Save "logcat-crash.txt" (((& adb logcat -d -b crash -v threadtime 2>$null)) -join "`n")
& adb logcat -G 16M 2>$null | Out-Null   # re-arm for tonight in case the phone rebooted

# Drain summary from diag\drains.log ("<epoch ms>`t<local time>" per line).
$drains = Join-Path $dir "diag\drains.log"
$nowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
$last = "—"; $gap = "—"; $n24 = 0
if (Test-Path $drains) {
  $t = @(Get-Content $drains | ForEach-Object { ($_ -split "`t")[0] } | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [long]$_ })
  if ($t.Count -gt 0) {
    $since = $nowMs - 86400000; $best = 0; $prev = -1
    foreach ($x in $t) {
      if ($x -lt $since) { $prev = $x; continue }
      $n24++
      if ($prev -ge 0) { $s = [Math]::Max($prev, $since); if ($x - $s -gt $best) { $best = $x - $s } }
      $prev = $x
    }
    if ($prev -ge 0 -and $nowMs - $prev -gt $best) { $best = $nowMs - $prev }
    $last = [DateTimeOffset]::FromUnixTimeMilliseconds($t[-1]).ToLocalTime().ToString("yyyy-MM-dd HH:mm")
    $m = [int][Math]::Floor($best / 60000)
    $gap = "{0} h {1} min" -f [Math]::Floor($m / 60), ($m % 60)
  }
}
$crashFile = Join-Path $dir "diag\crash.jsonl"
$crashes = if (Test-Path $crashFile) { @(Get-Content $crashFile | Where-Object { $_ }).Count } else { 0 }
$exits = @((Get-Content (Join-Path $dir "exit-info.txt")) | Where-Object { $_ -match '^\s*ApplicationExitInfo' }).Count
$level = if ($battery -match '(?m)^\s*level:\s*(\d+)') { $Matches[1] } else { "?" }
if (-not (Test-Path $soakLog)) {
  Set-Content -Path $soakLog -Encoding UTF8 -Value @(
    "# Soak log (local copy, from soak-pull)", "",
    "| Night | Date | Last drain (local) | Longest gap | Phone batt used | Strap batt | Bucket | Notes |",
    "| --- | --- | --- | --- | --- | --- | --- | --- |")
}
$rows = @(Get-Content $soakLog | Where-Object { $_ -match '^\| \d+ \|' })
$logged = @(Get-Content $soakLog | Where-Object { $_ -match "^\| [^|]* \| $day \|" }).Count -gt 0
$n = if ($Night) { $Night } else { $rows.Count + 1 - [int]$logged }

$summary = @"
Soak pull $day $(Get-Date -Format HH:mm)
Last drain:          $last
Longest gap, 24 h:   $gap   (fail if over 6 h)
Drains in 24 h:      $n24
Standby bucket:      $bucket   (10 active, 20 working, 30 frequent, 40 rare, 45 restricted)
Phone battery now:   $level %
Crash log lines:     $crashes   (diag\crash.jsonl, all time)
Exit-info records:   $exits   (exit-info.txt)

SOAK_LOG.md row (fill phone and strap battery by hand):
| $n | $day | $last | $gap | | | $bucket | $crashes crash lines, $exits exits |
"@
Save "summary.txt" $summary
Write-Output $summary
$row = ($summary -split "`n")[-1]
if ($logged) { Write-Output "`n$day is already in $soakLog; not appended again" }
else { Add-Content -Path $soakLog -Value $row -Encoding UTF8; Write-Output "`nRow appended to $soakLog" }
Write-Output "Saved to $dir"
