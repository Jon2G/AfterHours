# Issue #2 — Frozen app process still running (Teams, 77.74 MB)

Issue: https://github.com/Jon2G/AfterHours/issues/2
Reported: 2026-12-12. Teams (`com.microsoft.teams`, PID 14312, 77.74 MB)
cannot be opened while frozen, but its process stays resident.

## Root cause (main, v0.3.0)

Freezing only suspends the package; nothing ever stops the process:

- `service.sh` → `suspend_pkg()` runs `cmd package suspend --user 0 <pkg>`
  (fallback `pm suspend`). No `am force-stop`, no kill.
- `webroot/index.html` manual freeze (~line 405) runs the same
  `cmd package suspend` and nothing else.

Package suspension blocks launching and notifications, but a process that
was already running before the freeze window keeps living — exactly the
resident Teams PID reported.

## Fix

Add a stop step after a successful suspend, in both freeze paths:

1. `service.sh`: new `stop_pkg()` running
   `/system/bin/am force-stop --user 0 <pkg> </dev/null`, called from
   `suspend_pkg()` after suspend succeeds (suspend first, so the app cannot
   relaunch itself between stop and suspend). Keep the existing blocklist
   check and `</dev/null` stdin guard.
2. `webroot/index.html`: after the manual-freeze `cmd package suspend`
   succeeds, run the same `am force-stop --user 0 <pkg>`. Do not force-stop
   on unfreeze.

## Idempotence in the 45s loop

`apply_all()` re-applies every 45 seconds, so the stop must be cheap and
safe to repeat:

- Only force-stop when a process is actually resident (e.g. `pidof <pkg>`
  non-empty), so the steady state is a no-op and the log stays clean.
- This also covers respawn: if a frozen app's process reappears (push,
  scheduled job), the next loop iteration stops it again.
- Note `pidof` matches the main process name; `am force-stop` kills the
  whole package including `:remote`-style subprocesses, so one check on the
  main process is enough to trigger it. If a subprocess can outlive the
  main process, check for `<pkg>:` processes too before deciding it is gone.

## Verify

- Freeze Teams while it is running: no resident PID afterwards
  (`pidof com.microsoft.teams` empty, RAM freed), app still cannot open.
- Leave it frozen through several 45s loops: no repeated force-stop spam in
  `service.log`, process does not come back.
- Unfreeze: Teams opens normally on first launch (force-stop's stopped
  state must clear on explicit launch after unsuspend — confirm on device).
- Manual WebUI freeze/unfreeze behaves the same as the schedule path.
- Blocklisted packages (launcher, dialer, Settings, SystemUI, …) are never
  suspended or force-stopped.

## Release

- Bump `module.prop` version/versionCode (v0.3.1), update `CHANGELOG.md`
  and `update.json`, README wording if it still says freeze = suspend only.
- Close issue #2 with a kind note asking the reporter to try the new release.
