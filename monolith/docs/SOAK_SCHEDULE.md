<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Scheduling the soak pull (Gate 4)

`soak-pull` with `--once` (`-Once` on Windows) is safe to run on a timer: it
exits quietly with code 1 while no phone is on USB, pulls once the phone shows
up, appends that morning's row to `~/monolith-soak/soak-log.md`, and does
nothing for the rest of the day. So schedule it every 15 minutes through the
morning and just plug the phone in at breakfast.

**Don't leave the phone on the PC cable overnight.** Charging switches off Doze
and App Standby, so a night spent plugged in doesn't test background sync and
doesn't count toward the 7.

## One-time setup

1. Platform-tools (`adb`) installed, USB debugging on, and this PC authorised
   on the phone ("Always allow from this computer"), or the timer can't reach it.
2. Clone the repo somewhere stable (the task runs the script from there).
3. With the phone plugged in on the evening of night 1: `make soak-setup`
   (Windows: `soak-pull.ps1 -Setup`). Later pulls re-arm the 16 MB logcat
   buffer themselves, so a reboot mid-soak only loses that night's logcat.

## Windows (Task Scheduler)

In PowerShell, from the repo root (the task points at this clone):

```powershell
$script = (Resolve-Path monolith\scripts\soak-pull.ps1).Path
$action = New-ScheduledTaskAction -Execute "powershell.exe" `
  -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`" -Once"
$trigger = New-ScheduledTaskTrigger -Daily -At 6:30am
$trigger.Repetition = (New-ScheduledTaskTrigger -Once -At 6:30am `
  -RepetitionInterval (New-TimeSpan -Minutes 15) -RepetitionDuration (New-TimeSpan -Hours 5)).Repetition
Register-ScheduledTask -TaskName "Monolith soak pull" -Action $action -Trigger $trigger `
  -Settings (New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 10))
```

`adb` has to be on your user PATH (the task runs as you). Check it with
`Start-ScheduledTask "Monolith soak pull"` while the phone is plugged in, then
look in `%USERPROFILE%\monolith-soak\`. Remove after the soak:
`Unregister-ScheduledTask "Monolith soak pull" -Confirm:$false`.

## Linux and macOS (cron)

`crontab -e`, then add (fix the two paths: the repo, and where `adb` lives,
e.g. `~/Android/Sdk/platform-tools` or `/opt/homebrew/bin`):

```cron
*/15 6-11 * * * mkdir -p "$HOME/monolith-soak" && PATH="$HOME/Android/Sdk/platform-tools:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin" bash "$HOME/src/Monolith-V2/monolith/scripts/soak-pull.sh" --once >> "$HOME/monolith-soak/pull.log" 2>&1
```

cron's PATH is minimal, hence the explicit one. macOS asks once whether
`cron` may access files if the repo is under Desktop/Documents; keep it
elsewhere or allow it. Remove the line after night 7.

## Each morning

- Plug the phone in. Within 15 minutes `soak-log.md` has a new row and
  `~/monolith-soak/<date>/` holds the diag folder, exit-info, standby bucket,
  battery and logcat.
- Copy the row into `SOAK_LOG.md` with the phone battery used (Settings >
  Battery > Monolith) and strap battery filled in. Those two can't be read over
  ADB without root or biometric data, so they stay manual.
- Night numbers count up from the rows already in `soak-log.md`. Start a fresh
  soak by moving that file away. A skipped morning shifts the count; pass
  `--night N` / `-Night N` to that day's manual run to fix it.
