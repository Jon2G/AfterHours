# AfterHours

KernelSU / Magisk module that **freezes selected apps after a chosen time of day** via Android package suspension (`cmd package suspend`). Example: freeze Microsoft Teams after 18:00 so work stops following you home.

## Requirements

- Root (KernelSU Next or Magisk)
- No LSPosed — shell service + WebUI only

## Install

1. Flash `AfterHours-v*.zip` in KernelSU / Magisk.
2. Reboot (starts `service.sh`).
3. Open the module **WebUI** → browse apps (icons + names), set freeze / unfreeze times.

Default schedule: **18:00 → 07:00**, **weekdays only**.

## How it works

- Persist config under `/data/adb/AfterHours/` (`config`, `packages`, `pkg_overrides`, `status`, `service.log`).
- Late-start `service.sh` waits for boot, then every ~45s for each listed app:
  - Per-app override (`freeze` / `thaw`) wins
  - Else global override (`force_freeze` / `force_unfreeze`)
  - Else schedule window (overnight wrap) / weekdays-only
- Freeze = `cmd package suspend` plus `am force-stop` (app stays in launcher, cannot launch, no notifications, no resident process).

## WebUI

- Status: in/out of freeze window, global override, frozen count
- Browse apps page (cached catalog, background refresh, progress bar); optional Show system apps
- Per-app **Frozen** / **Active** badge; Freeze / Unfreeze override; Clear override; Remove
- Global Freeze all / Unfreeze all with confirm

## Local build

```bash
export JAVA_HOME=$(/usr/libexec/java_home -v 21)   # or any JDK 17+
OUT_DIR=./out ./scripts/pack-module.sh
# → out/AfterHours-v0.3.0.zip
```

## Risks

- Suspended apps may lose alarms, widgets, or pending notifications until unsuspended.
- Do not add system-critical packages; the service blocklists dialer, launcher, Settings, SystemUI, and similar.
- Emergency thaw: WebUI **Unfreeze now**, or set `override=force_unfreeze` / remove the package from `packages`, or disable the module.

## Release

1. Bump `version` / `versionCode` in `module.prop`.
2. Update `CHANGELOG.md`.
3. Push a tag matching `module.prop` `version` (e.g. `v0.1.0`).
