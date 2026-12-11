#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Morning soak pull (Gate 4), run on the PC with the phone on USB debugging.
# Writes everything into <out>/<YYYY-MM-DD>/, prints a SOAK_LOG.md row and
# appends it to <out>/soak-log.md (one row per day; night number counts up on
# its own unless --night is given). Nothing here is for the repo: the default
# output folder is outside it. Scheduling: monolith/docs/SOAK_SCHEDULE.md.
#
#   bash monolith/scripts/soak-pull.sh [--night N] [--out DIR] [--setup] [--once]
#     --once    for a scheduled run: do nothing if today is already in soak-log.md
#     --setup   once per phone boot: grows logcat buffers to 16 MB so a night fits
#
# Reads (no root, release build): the app's diag folder in its external files
# dir (crash log, JVM crashes, process exit reasons, drain times), dumpsys
# exit-info / standby bucket / deviceidle / battery / batterystats, and logcat.
# PowerShell twin: soak-pull.ps1 (same output).
set -euo pipefail
APP_ID=dev.monolith_v2.strap
DIAG=/sdcard/Android/data/$APP_ID/files/monolith/diag
out="$HOME/monolith-soak"; night=""; setup=0; once=0
while [ $# -gt 0 ]; do
  case "$1" in
    --night) night=$2; shift 2 ;;
    --out) out=$2; shift 2 ;;
    --setup) setup=1; shift ;;
    --once) once=1; shift ;;
    *) echo "unknown option $1" >&2; exit 2 ;;
  esac
done

day=$(date +%F)
log="$out/soak-log.md"
if [ $once = 1 ] && [ -f "$log" ] && grep -q "^| [^|]* | $day |" "$log"; then
  echo "$day already pulled ($log)"; exit 0
fi

command -v adb >/dev/null || { echo "adb not on PATH (Android platform-tools)" >&2; exit 1; }
[ "$(adb get-state 2>/dev/null || true)" = device ] ||
  { echo "No phone: plug in, unlock, accept the USB debugging prompt" >&2; exit 1; }

if [ $setup = 1 ]; then
  adb logcat -G 16M && echo "logcat buffers set to 16 MB (until the phone reboots)"
  exit 0
fi

dir="$out/$day"
mkdir -p "$dir"
sh() { adb shell "$@" 2>&1 | tr -d '\r'; }

adb pull "$DIAG" "$dir/" >/dev/null 2>&1 || echo "(no diag folder on the phone yet)" > "$dir/diag-missing.txt"
sh dumpsys activity exit-info "$APP_ID" > "$dir/exit-info.txt"
bucket=$(sh am get-standby-bucket "$APP_ID" | tail -1)
echo "$bucket" > "$dir/standby-bucket.txt"
sh dumpsys deviceidle whitelist | grep -i monolith > "$dir/deviceidle.txt" || echo "(not on the deviceidle whitelist)" > "$dir/deviceidle.txt"
sh cmd appops get "$APP_ID" RUN_ANY_IN_BACKGROUND > "$dir/appops.txt"
sh dumpsys battery > "$dir/phone-battery.txt"
sh dumpsys batterystats "$APP_ID" > "$dir/batterystats.txt"
sh dumpsys package "$APP_ID" | grep -E "versionName|versionCode|lastUpdateTime" > "$dir/package.txt" || true
adb logcat -d -b main,system,crash -v threadtime 2>/dev/null | tr -d '\r' |
  grep -iE "flutter|edge|monolith|$APP_ID|AndroidRuntime|FATAL" > "$dir/logcat.txt" || true
adb logcat -d -b crash -v threadtime 2>/dev/null | tr -d '\r' > "$dir/logcat-crash.txt" || true
adb logcat -G 16M >/dev/null 2>&1 || true   # re-arm for tonight in case the phone rebooted

# Drain summary from diag/drains.log ("<epoch ms>\t<local time>" per line).
drains="$dir/diag/drains.log"
now_ms=$(( $(date +%s) * 1000 ))
last="—"; gap="—"; n24=0
if [ -s "$drains" ]; then
  read -r last_ms gap_min n24 < <(awk -F'\t' -v now="$now_ms" '
    $1 ~ /^[0-9]+$/ { t[n++] = $1 }
    END {
      if (n == 0) { print "- - 0"; exit }
      since = now - 86400000; best = 0; c = 0; prev = -1
      for (i = 0; i < n; i++) {
        if (t[i] < since) { prev = t[i]; continue }
        c++
        if (prev >= 0) { s = (prev > since ? prev : since); if (t[i] - s > best) best = t[i] - s }
        prev = t[i]
      }
      if (prev >= 0 && now - prev > best) best = now - prev
      print t[n-1], int(best / 60000), c
    }' "$drains")
  if [ "$last_ms" != "-" ]; then
    last=$(date -d "@$(( last_ms / 1000 ))" '+%Y-%m-%d %H:%M' 2>/dev/null || date -r "$(( last_ms / 1000 ))" '+%Y-%m-%d %H:%M')
    gap="$(( gap_min / 60 )) h $(( gap_min % 60 )) min"
  fi
fi
if [ ! -f "$log" ]; then
  printf '%s\n' "# Soak log (local copy, from soak-pull)" "" \
    "| Night | Date | Last drain (local) | Longest gap | Phone batt used | Strap batt | Bucket | Notes |" \
    "| --- | --- | --- | --- | --- | --- | --- | --- |" > "$log"
fi
logged=0; grep -q "^| [^|]* | $day |" "$log" && logged=1
[ -n "$night" ] || night=$(( $(grep -cE '^\| [0-9]+ \|' "$log" || true) + 1 - logged ))
crashes=0
[ -f "$dir/diag/crash.jsonl" ] && crashes=$(grep -c . "$dir/diag/crash.jsonl" || true)
exits=$(grep -cE "^\s*ApplicationExitInfo" "$dir/exit-info.txt" || true)
level=$(awk -F': ' '/^ *level:/ {print $2; exit}' "$dir/phone-battery.txt")

{
  echo "Soak pull $day $(date +%H:%M)"
  echo "Last drain:          $last"
  echo "Longest gap, 24 h:   $gap   (fail if over 6 h)"
  echo "Drains in 24 h:      $n24"
  echo "Standby bucket:      $bucket   (10 active, 20 working, 30 frequent, 40 rare, 45 restricted)"
  echo "Phone battery now:   ${level:-?} %"
  echo "Crash log lines:     $crashes   (diag/crash.jsonl, all time)"
  echo "Exit-info records:   $exits   (exit-info.txt)"
  echo
  echo "SOAK_LOG.md row (fill phone and strap battery by hand):"
  row="| $night | $day | $last | $gap | | | $bucket | ${crashes} crash lines, ${exits} exits |"
  echo "$row"
} | tee "$dir/summary.txt"
row=$(tail -1 "$dir/summary.txt")
if [ $logged = 1 ]; then
  echo; echo "$day is already in $log; not appended again"
else
  echo "$row" >> "$log"; echo; echo "Row appended to $log"
fi
echo "Saved to $dir"
