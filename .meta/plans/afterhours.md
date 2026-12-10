# AfterHours

## Idea

Root module that freezes selected apps after a chosen time of day.
Example: freeze Microsoft Teams after 18:00 so work stops following you home.

## User story

- Pick one or more apps.
- Set a freeze time and an unfreeze time, per app or per schedule.
- At freeze time the app is force-stopped/frozen: no notifications, no background work, cannot be opened accidentally.
- At unfreeze time the app returns to normal automatically.
- Optional weekday-only schedules, temporary override with a deliberate friction step.

## Mechanism options to evaluate

1. `pm disable` / `pm enable` as root: strongest freeze, app disappears from launcher, may break widgets/shortcuts and alarms.
2. `am force-stop` + suspend package (`pm suspend` / PackageManager.setPackagesSuspended): app stays visible but cannot launch, shows suspended dialog.
3. AppOps / standby bucket restrictions: softer, notifications may still arrive.
4. LSPosed hooks: only if a system gate needs bypassing.

Preferred first prototype: package suspension, because it is reversible, visible, and does not remove the app from the launcher. Validate on Pixel 11 Pro XL / KernelSU Next.

## Architecture

- Magisk/KernelSU module with a small daemon or scheduled service script.
- Companion app or WebUI for app selection and schedules.
- Persist schedules by package name, not UID.
- Re-apply state on boot, time change, and timezone change.
- Fail safe: never freeze system-critical packages, dialer, launcher, or the companion itself.

## MVP

- Select apps, one daily freeze/unfreeze window, weekday toggle.
- Manual freeze/unfreeze now.
- Status view showing frozen apps and next transition.

## Risks

- Suspended apps may lose alarms, widgets, or pending notifications.
- Work-profile apps may need separate handling.
- OEM Android versions may change suspension behavior.
- Emergency override must be possible but deliberate.

## Done when

- Teams freezes at 18:00 and unfreezes at the chosen morning time on the Pixel.
- Reboot during frozen window keeps the app frozen.
- Override works and is logged in the UI.
- Flashable zip installs on Magisk and KernelSU Next.
