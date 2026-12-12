# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.3.1] - 2026-12-12

### Fixed
- Force-stop frozen apps after suspend so processes (e.g. Teams) do not keep consuming RAM ([#2](https://github.com/Jon2G/AfterHours/issues/2))

## [0.3.0] - 2026-12-10

### Added
- Full-page Browse apps view (no picker modal) with search and Show system apps toggle + danger warning
- Catalog cache with background refresh and progress bar while scanning / caching icons

### Fixed
- Confirm dialog no longer stays on screen after Cancel / Confirm (`display:block` removed)

## [0.2.0] - 2026-12-10

### Added
- WebUI app picker with icons and labels (AppCatalog dex helper)
- Clear status: schedule window, global override, frozen count
- Per-app Freeze / Unfreeze override (survives schedule loop) with Clear override

### Changed
- Service applies freeze/thaw per package (pkg override → global override → schedule)

## [0.1.0] - 2026-12-10

### Added
- Magisk / KernelSU Next module that suspends selected apps on a daily freeze/unfreeze window
- Overnight schedule wrap (e.g. 18:00 → 07:00) and weekdays-only toggle
- Manual freeze / unfreeze override with WebUI confirm friction
- Reboot-safe reapply via late-start `service.sh`
- KernelSU / MMRL WebUI for schedule, package list, and status
- Fail-safe blocklist for dialer, launcher, Settings, SystemUI, and similar

### Notes
- Suspension can hide notifications and break alarms/widgets for frozen apps until unsuspended

[Unreleased]: https://github.com/Jon2G/AfterHours/compare/v0.3.1...HEAD
[0.3.1]: https://github.com/Jon2G/AfterHours/releases/tag/v0.3.1
[0.3.0]: https://github.com/Jon2G/AfterHours/releases/tag/v0.3.0
[0.2.0]: https://github.com/Jon2G/AfterHours/releases/tag/v0.2.0
[0.1.0]: https://github.com/Jon2G/AfterHours/releases/tag/v0.1.0
