# SPDX-License-Identifier: AGPL-3.0-only
# Windows twin of phone-setup.sh: installs the latest Monolith release over
# USB and applies the background settings adb can set. Temp folder, deleted on exit.
$ErrorActionPreference = "Stop"
$App = "dev.monolith_v2.strap"; $Repo = "Demonad112/Monolith-V2"
$work = Join-Path $env:TEMP ("monolith-setup-" + [guid]::NewGuid()); New-Item -ItemType Directory $work | Out-Null
try {
  $adb = (Get-Command adb -ErrorAction SilentlyContinue).Source
  if (-not $adb) {
    Write-Host "Fetching Android platform-tools (temporary)..."
    Invoke-WebRequest "https://dl.google.com/android/repository/platform-tools-latest-windows.zip" -OutFile "$work\pt.zip"
    Expand-Archive "$work\pt.zip" $work; $adb = "$work\platform-tools\adb.exe"
  }
  Write-Host "Fetching the latest Monolith release..."
  $rel = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest"
  $asset = $rel.assets | Where-Object name -like "*.apk" | Select-Object -First 1
  if (-not $asset) { throw "No release APK found on $Repo" }
  Invoke-WebRequest $asset.browser_download_url -OutFile "$work\monolith.apk"
  Write-Host "Plug in the phone (USB debugging on) and accept the prompt on screen..."
  & $adb wait-for-device
  function Sh { $ErrorActionPreference = "Continue"; (& $adb shell @args 2>&1 | Out-String).Trim() }
  if ((Sh pm list packages com.whoop.android) -match "whoop") {
    throw "STOP: the official WHOOP app is installed. Uninstall it before pairing (it can push firmware)."
  }
  & $adb install -r "$work\monolith.apk"
  foreach ($p in "POST_NOTIFICATIONS","BLUETOOTH_SCAN","BLUETOOTH_CONNECT","ACCESS_FINE_LOCATION","ACTIVITY_RECOGNITION") {
    Sh pm grant $App "android.permission.$p" | Out-Null
  }
  Sh dumpsys deviceidle whitelist "+$App"
  Sh cmd appops set $App RUN_ANY_IN_BACKGROUND allow
  Sh cmd appops set $App RUN_IN_BACKGROUND allow
  Sh am set-standby-bucket $App active | Out-Null
  Write-Host "`nDone. Standby bucket: $((Sh am get-standby-bucket $App) -split "`n" | Select-Object -Last 1) (10 = active)."
  Write-Host "By hand on the phone: Settings > Battery > Background usage limits > Never auto sleeping apps > add Monolith;"
  Write-Host "App info > Monolith > Battery > Unrestricted. Then open Monolith and pair the WHOOP 4.0."
} finally { Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }
